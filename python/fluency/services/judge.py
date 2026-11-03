"""Serviço HTTP de julgamento (docs/05, docs/07 itens 51 e 61): só leva o pacote e a resposta ao fluency.judge.

Fica fora de fluency/judge/ porque a camada HTTP não muda resultado e não entra no judge_code_sha256. O contrato
está em data/contracts/judge/v1.json. Só recebe texto, nunca áudio (regra 1), não lê storage/ e não grava as
respostas em log.

Uso, de python/: JUDGE_PACK=<pasta> uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 8001
Sem JUDGE_PACK, usa tmp/packs/current. Os limites do pedido mudam com JUDGE_ANSWER_MAX_CHARS, JUDGE_WORD_MAX_CHARS e
JUDGE_ITEM_ID_MAX_CHARS (padrões em Limits); com um valor inválido, o serviço não sobe.
"""

import dataclasses
import json
import logging
import os
import re
import threading
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, ConfigDict, Field, field_validator

from fluency.content.make_pack import MANIFEST, judge_code_digest, verify_pack
from fluency.judge.pack import Pack
from fluency.paths import PACKS

log = logging.getLogger("uvicorn.error")   # o logger de eventos do uvicorn: a versão carregada aparece no docker logs

NO_PACK = {"pack_version": None, "content_sha256": None}


class LimitError(ValueError):
    """Um limite configurado com um valor que não serve."""


@dataclasses.dataclass(frozen=True)
class Limits:
    """Os limites do pedido (data/README.md, "Limites do pedido"; valores aprovados pelo usuário em 2026-11-03).
    Cada um muda com a variável JUDGE_<NOME EM MAIÚSCULAS>, e o do corpo sai dos outros três."""

    # A resposta mais longa de todo o material tem 76 caracteres, e 1.000 são cerca de um minuto de fala; o pior caso
    # medido dos moldes e das regras fixas com isso fica em cerca de 25 ms.
    answer_max_chars: int = 1000
    # A maior palavra do CMUdict tem 28 caracteres. Uma "palavra" maior que isto é base64, e não uma fala.
    word_max_chars: int = 64
    item_id_max_chars: int = 64

    @property
    def body_max_bytes(self):
        """6 bytes por caractere da resposta (um \\uXXXX), 1 por caractere do item_id (os IDs do conteúdo são ASCII)
        e 64 para os nomes dos campos e a pontuação. Cabe todo pedido que o app manda, em UTF-8 cru; o que não
        cabe está em data/README.md."""
        return self.answer_max_chars * 6 + self.item_id_max_chars + 64

    @staticmethod
    def variable(name):
        return f"JUDGE_{name.upper()}"

    @classmethod
    def from_env(cls, env):
        """Os limites das variáveis de ambiente. Variável ausente ou vazia fica no padrão, como o JUDGE_PACK."""
        values, problems = {}, []
        for field in dataclasses.fields(cls):
            name = cls.variable(field.name)
            raw = env.get(name, "").strip()
            if not raw:
                continue
            if re.fullmatch(r"[0-9]+", raw) and int(raw) > 0:
                values[field.name] = int(raw)
            else:
                problems.append(f"{name}={env[name]!r} não é um número inteiro maior que zero. "
                                f"Corrija o valor ou apague a variável para usar o padrão, {field.default}.")
        if problems:
            raise LimitError("\n  ".join(problems))
        return cls(**values)

    def as_dict(self):
        return dataclasses.asdict(self) | {"body_max_bytes": self.body_max_bytes}


def request_model(limits):
    """O corpo do POST /v1/judge, com os limites desta subida."""

    class JudgeRequest(BaseModel):
        model_config = ConfigDict(extra="forbid", strict=True)

        item_id: str = Field(min_length=1, max_length=limits.item_id_max_chars)
        answer: str = Field(max_length=limits.answer_max_chars)

        @field_validator("answer")
        @classmethod
        def only_speech(cls, value):
            if any(len(word) > limits.word_max_chars for word in value.split()):
                raise ValueError(f"palavra com mais de {limits.word_max_chars} caracteres: este serviço só recebe texto falado")
            return value

    return JudgeRequest


@dataclasses.dataclass(frozen=True)
class Loaded:
    """O pacote em uso e o hash do conteúdo dele. Ficam juntos para trocar numa atribuição só."""

    pack: Pack
    content_sha256: str

    def stamp(self):
        """O que diz de qual pacote saiu uma resposta (regra 8 da carga): a versão e o conteúdo dela."""
        return {"pack_version": self.pack.version, "content_sha256": self.content_sha256}


class JudgeService:
    """O pacote em uso. Quem julga lê self.loaded uma vez, e a troca é uma atribuição só: cada resposta sai
    inteira de um pacote, o velho ou o novo."""

    def __init__(self, pack_dir):
        self.pack_dir = Path(pack_dir)
        self.code_sha256 = judge_code_digest()
        self.loaded = None
        self.problems = ["o pacote ainda não foi carregado"]
        self._loading = threading.Lock()

    def _read(self, folder):
        """(Loaded, problemas). A pasta já vem resolvida: verify_pack, Pack e o manifesto leem a mesma versão."""
        try:
            problems = verify_pack(folder)
            if problems:
                return None, problems
            pack = Pack(folder)
            if pack.judge_code_sha256 != self.code_sha256:
                return None, ["judge_code_sha256 não confere: o código em disco mudou depois da subida; reinicie o serviço"]
            # O Pack não guarda este hash; o verify_pack acabou de conferi-lo contra os arquivos.
            content_sha256 = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))["content_sha256"]
            return Loaded(pack, content_sha256), []
        except (Exception, SystemExit) as e:   # load_slots usa SystemExit em lacuna circular
            return None, [f"pacote inválido: {type(e).__name__}: {e}"]

    def load(self):
        """Lê o pacote de novo. Com problema, mantém o que está carregado e devolve os problemas."""
        with self._loading:
            try:
                folder = self.pack_dir.resolve()
            except (OSError, RuntimeError) as e:
                loaded, problems = None, [f"pacote inválido: {type(e).__name__}: {e}"]
            else:
                loaded, problems = self._read(folder)
            if problems:
                log.warning("pacote recusado (%s): %s", self.pack_dir, "; ".join(problems))
                if self.loaded is None:
                    self.problems = problems
                return problems
            self.loaded, self.problems = loaded, []
            log.info("pacote %s carregado, conteúdo %s", loaded.pack.version, loaded.content_sha256)
            return []

    def stamp(self):
        loaded = self.loaded
        return loaded.stamp() if loaded else dict(NO_PACK)


def create_app(pack_dir=None, limits=None):
    """O app do serviço. Sem argumentos, a pasta e os limites vêm das variáveis de ambiente (LimitError se um
    limite não serve)."""
    limits = limits or Limits.from_env(os.environ)
    service = JudgeService(pack_dir or os.environ.get("JUDGE_PACK") or PACKS / "current")
    JudgeRequest = request_model(limits)

    @asynccontextmanager
    async def lifespan(_app):
        log.info("limites: resposta %d caracteres, palavra %d, item_id %d, corpo %d bytes", limits.answer_max_chars,
                 limits.word_max_chars, limits.item_id_max_chars, limits.body_max_bytes)
        service.load()   # pacote inválido: fica de pé em 503, dizendo o motivo
        yield

    app = FastAPI(title="Fluency Lab: Judge", lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.service = service
    app.state.limits = limits

    @app.middleware("http")
    async def limit_body(request, call_next):
        # Antes de ler o corpo: áudio não chega nem a ficar na memória. Sem Content-Length, o tamanho não se confere.
        length = request.headers.get("content-length", "0")
        if "transfer-encoding" in request.headers or not length.isdigit() or int(length) > limits.body_max_bytes:
            return JSONResponse({**service.stamp(), "error": "body_too_large"}, status_code=413)
        return await call_next(request)

    @app.exception_handler(RequestValidationError)
    async def invalid_request(_request, error):
        # Sem o campo input do padrão do FastAPI, que devolveria a resposta do usuário.
        detail = [{"loc": list(e["loc"]), "type": e["type"], "msg": e["msg"]} for e in error.errors()]
        return JSONResponse({**service.stamp(), "error": "invalid_request", "detail": detail}, status_code=422)

    @app.post("/v1/judge")
    def judge(request: JudgeRequest):
        loaded = service.loaded
        if loaded is None:
            return JSONResponse({**NO_PACK, "error": "no_pack", "problems": service.problems}, status_code=503)
        if request.item_id not in loaded.pack.items:
            return JSONResponse({**loaded.stamp(), "error": "unknown_item"}, status_code=404)
        verdict = loaded.pack.judge(request.item_id, request.answer)
        return {**loaded.stamp(), "result": verdict["result"], "hits": verdict["hits"], "review": verdict["review"]}

    @app.get("/v1/health")
    def health():
        loaded = service.loaded
        body = {**(loaded.stamp() if loaded else NO_PACK), "judge_code_sha256": service.code_sha256}
        if loaded is None:
            return JSONResponse({"status": "unavailable", **body, "problems": service.problems}, status_code=503)
        return {"status": "ok", **body}

    @app.post("/v1/reload")
    def reload():
        problems = service.load()
        body = {**service.stamp(), "judge_code_sha256": service.code_sha256}
        if problems:
            return JSONResponse({"status": "rejected", **body, "problems": problems}, status_code=409)
        return {"status": "ok", **body}

    return app


try:
    app = create_app()
except LimitError as e:   # sem traceback: a mensagem já diz o que fazer
    raise SystemExit(f"O Judge não sobe:\n  {e}") from None
