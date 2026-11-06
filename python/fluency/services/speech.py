"""Serviço HTTP de transcrição (docs/05; docs/07, item 62): recebe o FLAC da tentativa e devolve as duas transcrições.

Só leva o corpo ao fluency.speech, que confere, decodifica e chama o motor. Por isso fica fora de fluency/speech/ e do
speech_code_sha256. O contrato está em data/contracts/speech/v1.json. Recebe só o áudio, sem o item nem a resposta
esperada; não lê nem grava arquivo; e não põe áudio nem texto em log, erro ou traceback (regra 1).

Uso, de python/: SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 5002
SPEECH_ENGINE escolhe o motor (hoje só há o scripted, o falso, que lê o texto do cabeçalho X-Fake-Transcript).
SPEECH_MAX_DURATION_MS muda o limite de duração (padrão em Limits), e o do corpo sai dele. Sem motor, ou com um valor
inválido, o serviço não sobe.
"""

import base64
import binascii
import dataclasses
import json
import logging
import os
import re
import threading
import traceback
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

from fluency.speech import engines, speech_code_digest
from fluency.speech.streaminfo import InvalidAudio
from fluency.speech.transcribe import AudioTooLong, TranscriptionFailed, transcribe

log = logging.getLogger("uvicorn.error")   # o logger de eventos do uvicorn: aparece no docker logs

MEDIA_TYPE = "audio/flac"
FAKE_HEADER = "x-fake-transcript"
_BASE64URL = re.compile(r"[A-Za-z0-9_-]*={0,2}")
_DIGITS = re.compile(r"[0-9]+")


class ConfigError(ValueError):
    """Uma variável de ambiente com um valor que não serve."""


class ScriptError(ValueError):
    """O X-Fake-Transcript não serve. reason vai na resposta; o valor do cabeçalho, nunca."""

    def __init__(self, reason):
        super().__init__(reason)
        self.reason = reason


@dataclasses.dataclass(frozen=True)
class Limits:
    """Os limites do pedido (data/README.md, "contracts/speech/v1.json"). max_duration_ms muda com
    SPEECH_MAX_DURATION_MS, e o do corpo sai dele."""

    # A gravação de um drill vai até 60 s (docs/03, "Gravação"; usuário, 2026-11-03).
    max_duration_ms: int = 60_000

    @property
    def body_max_bytes(self):
        """O pior caso do FLAC guarda as amostras cruas: 32 bytes por ms, a 16 kHz e 16 bits. Mais 1/16 para os
        cabeçalhos dos quadros (34 por ms) e 64 KiB para os metadados."""
        return self.max_duration_ms * 34 + 65_536

    @classmethod
    def from_env(cls, env):
        """Variável ausente ou vazia fica no padrão."""
        raw = env.get("SPEECH_MAX_DURATION_MS", "").strip()
        if not raw:
            return cls()
        if _DIGITS.fullmatch(raw) and int(raw) > 0:
            return cls(int(raw))
        raise ConfigError(f"SPEECH_MAX_DURATION_MS={env['SPEECH_MAX_DURATION_MS']!r} não é um número inteiro maior que "
                          f"zero. Corrija o valor ou apague a variável para usar o padrão, {cls.max_duration_ms}.")

    def as_dict(self):
        return dataclasses.asdict(self) | {"body_max_bytes": self.body_max_bytes}


def engine_from_env(env):
    """O nome do motor, de SPEECH_ENGINE. ConfigError se falta, se não existe ou se não está nesta instalação."""
    name = env.get("SPEECH_ENGINE", "").strip()
    names = ", ".join(sorted(engines.ENGINES))
    if not name:
        raise ConfigError(f"SPEECH_ENGINE não foi definida. Use um destes motores: {names}.")
    if not engines.available(name):
        raise ConfigError(f"SPEECH_ENGINE={name!r} não é um motor desta instalação. Use um destes: {names}.")
    return name


def read_script(value):
    """O roteiro do motor falso, do cabeçalho X-Fake-Transcript: o JSON {"display": ..., "proof": ...}, em UTF-8 e
    base64url, com ou sem o "=" do fim. ScriptError com o motivo."""
    if value is None:
        raise ScriptError("missing")
    stripped = value.rstrip("=")
    if not _BASE64URL.fullmatch(value) or len(stripped) % 4 == 1:
        raise ScriptError("not_base64url")
    try:
        raw = base64.urlsafe_b64decode(stripped + "=" * (-len(stripped) % 4))
    except (binascii.Error, ValueError):
        raise ScriptError("not_base64url") from None
    try:
        script = json.loads(raw.decode("utf-8"))
    except ValueError:   # inclui o UnicodeDecodeError
        raise ScriptError("not_json") from None
    if not isinstance(script, dict) or set(script) != set(engines.ROLES) or not all(isinstance(v, str) for v in script.values()):
        raise ScriptError("fields")
    return script


@dataclasses.dataclass(frozen=True)
class Status:
    """O estado do motor. Troca numa atribuição só, para quem lê ver o motor e a identidade dele juntos."""

    state: str                  # loading, ok ou unavailable
    engine: object = None
    identity: dict | None = None
    problems: tuple = ()


class SpeechService:
    """O motor em uso. Ele carrega numa thread, porque os modelos podem demorar, e até lá o serviço responde 503."""

    def __init__(self, engine_name, loader):
        self.engine_name, self._loader = engine_name, loader
        self.code_sha256 = speech_code_digest()
        self.status = Status("loading")
        self.lock = threading.Lock()   # uma transcrição por vez
        self.settled = threading.Event()

    def start(self):
        threading.Thread(target=self._load, name="speech-load", daemon=True).start()

    def _load(self):
        try:
            engine = self._loader(self.engine_name)
            identity = engines.describe(engine)
        except Exception as e:   # na carga ainda não há áudio nem texto: a mensagem pode ir para o log
            self.status = Status("unavailable", problems=(f"o motor {self.engine_name} não carregou: {type(e).__name__}: {e}",))
            log.warning("%s", self.status.problems[0])
        else:
            self.status = Status("ok", engine, identity)
            log.info("motor %s carregado: origin %s, config %s", self.engine_name, identity["origin"], identity["config_sha256"])
        finally:
            self.settled.set()


def _where(error):
    """Onde o erro aconteceu, sem a mensagem dele: arquivo, linha e função dos últimos quadros."""
    frames = traceback.extract_tb(error.__traceback__)[-3:]
    return " ← ".join(f"{Path(f.filename).name}:{f.lineno} ({f.name})" for f in reversed(frames)) or "?"


def _media_type(value):
    return (value or "").split(";")[0].strip().lower()


def create_app(engine_name=None, limits=None, loader=engines.load):
    """O app do serviço. Sem argumentos, o motor e os limites vêm das variáveis de ambiente (ConfigError se não
    servem). loader(nome) devolve o motor; os testes trocam por motores de teste."""
    limits = limits or Limits.from_env(os.environ)
    service = SpeechService(engine_name or engine_from_env(os.environ), loader)

    @asynccontextmanager
    async def lifespan(_app):
        log.info("motor %s; limites: duração %d ms, corpo %d bytes", service.engine_name, limits.max_duration_ms,
                 limits.body_max_bytes)
        service.start()
        yield

    app = FastAPI(title="Fluency Lab: Speech", lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.service = service
    app.state.limits = limits

    @app.middleware("http")
    async def limit_body(request, call_next):
        # Antes de ler o corpo: o que passa do limite nem chega à memória. Sem Content-Length, o tamanho não se confere.
        length = request.headers.get("content-length", "0")
        if "transfer-encoding" in request.headers or not _DIGITS.fullmatch(length) or int(length) > limits.body_max_bytes:
            return JSONResponse({"error": "body_too_large", "body_max_bytes": limits.body_max_bytes}, status_code=413)
        return await call_next(request)

    @app.post("/v1/transcribe")
    async def transcribe_audio(request: Request):
        if _media_type(request.headers.get("content-type")) != MEDIA_TYPE:
            return JSONResponse({"error": "unsupported_media_type", "expected": MEDIA_TYPE}, status_code=415)
        status = service.status
        if status.state != "ok":
            return _not_ready(status)
        script = None
        if status.engine.uses_script:
            try:
                script = read_script(request.headers.get(FAKE_HEADER))
            except ScriptError as e:
                return JSONResponse({"error": "invalid_fake_transcript", "reason": e.reason}, status_code=422)
        body = await request.body()
        try:
            result = await run_in_threadpool(transcribe, body, status.engine, max_duration_ms=limits.max_duration_ms,
                                             script=script, lock=service.lock)
        except InvalidAudio as e:
            return JSONResponse({"error": "invalid_audio", **e.as_dict()}, status_code=422)
        except AudioTooLong as e:
            return JSONResponse({"error": "audio_too_long", "duration_ms": e.duration_ms,
                                 "max_duration_ms": e.max_duration_ms}, status_code=422)
        except TranscriptionFailed as e:   # só o papel e o tipo do erro do motor
            log.error("a transcrição falhou: %s, em %s", e, _where(e.__context__ or e))
            return JSONResponse({"error": "transcription_failed"}, status_code=500)
        except Exception as e:   # um erro nosso: o tipo e o lugar, nunca a mensagem, que pode trazer o texto
            log.error("a transcrição falhou: %s, em %s", type(e).__name__, _where(e))
            return JSONResponse({"error": "transcription_failed"}, status_code=500)
        identity = status.identity
        return {"origin": identity["origin"], "speech_code_sha256": service.code_sha256,
                "config_sha256": identity["config_sha256"], **result.as_dict()}

    @app.get("/v1/health")
    def health():
        status = service.status
        identity = status.identity or {"origin": None, "config_sha256": None, "models": None}
        body = {"status": status.state, **identity, "speech_code_sha256": service.code_sha256, "limits": limits.as_dict()}
        if status.state == "unavailable":
            body["problems"] = list(status.problems)
        return body if status.state == "ok" else JSONResponse(body, status_code=503)

    return app


def _not_ready(status):
    body = {"error": status.state}
    if status.state == "unavailable":
        body["problems"] = list(status.problems)
    return JSONResponse(body, status_code=503)


def __getattr__(name):
    """O app só nasce quando o uvicorn o pede (fluency.services.speech:app). Assim, importar o módulo, como fazem os
    testes, não exige SPEECH_ENGINE."""
    if name != "app":
        raise AttributeError(f"module {__name__!r} has no attribute {name!r}")
    try:
        application = create_app()
    except ConfigError as e:   # sem traceback: a mensagem já diz o que fazer
        raise SystemExit(f"O Speech não sobe:\n  {e}") from None
    globals()["app"] = application
    return application
