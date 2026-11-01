"""Serviço HTTP de julgamento (docs/05, docs/07 itens 51 e 61): só leva o pacote e a resposta ao fluency.judge.

Fica fora de fluency/judge/ porque a camada HTTP não muda resultado e não entra no judge_code_sha256. O contrato
está em data/contracts/judge/v1.json. Só recebe texto, nunca áudio (regra 1), não lê storage/ e não grava as
respostas em log.

Uso, de python/: JUDGE_PACK=<pasta> uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 8001
Sem JUDGE_PACK, usa tmp/packs/current.
"""

import logging
import os
import threading
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, ConfigDict, Field, field_validator

from fluency.content.make_pack import judge_code_digest, verify_pack
from fluency.judge.pack import Pack
from fluency.paths import PACKS

log = logging.getLogger("uvicorn.error")   # o logger de eventos do uvicorn: a versão carregada aparece no docker logs

# Propostas com medição (data/README.md, "Limites"). A resposta mais longa de todo o material tem 76 caracteres,
# e 1.000 são cerca de um minuto de fala; o pior caso medido dos moldes e das regras fixas com isso fica em cerca de 25 ms.
ANSWER_MAX_CHARS = 1000
# A maior palavra do CMUdict tem 28 caracteres. Uma "palavra" maior que isto é base64, e não uma fala.
WORD_MAX_CHARS = 64
ITEM_ID_MAX_CHARS = 64
# O pior JSON válido: cada caractere escrito como \uXXXX, mais os nomes dos campos.
BODY_MAX_BYTES = ANSWER_MAX_CHARS * 6 + ITEM_ID_MAX_CHARS + 64


class JudgeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

    item_id: str = Field(min_length=1, max_length=ITEM_ID_MAX_CHARS)
    answer: str = Field(max_length=ANSWER_MAX_CHARS)

    @field_validator("answer")
    @classmethod
    def only_speech(cls, value):
        if any(len(word) > WORD_MAX_CHARS for word in value.split()):
            raise ValueError(f"palavra com mais de {WORD_MAX_CHARS} caracteres: este serviço só recebe texto falado")
        return value


class JudgeService:
    """O pacote em uso. Quem julga lê self.pack uma vez, e a troca é uma atribuição só: cada resposta sai
    inteira de um pacote, o velho ou o novo."""

    def __init__(self, pack_dir):
        self.pack_dir = Path(pack_dir)
        self.code_sha256 = judge_code_digest()
        self.pack = None
        self.problems = ["o pacote ainda não foi carregado"]
        self._loading = threading.Lock()

    def _read(self, folder):
        """(pacote, problemas). A pasta já vem resolvida: verify_pack e Pack leem a mesma versão."""
        try:
            problems = verify_pack(folder)
            if problems:
                return None, problems
            pack = Pack(folder)
            if pack.judge_code_sha256 != self.code_sha256:
                return None, ["judge_code_sha256 não confere: o código em disco mudou depois da subida; reinicie o serviço"]
            return pack, []
        except (Exception, SystemExit) as e:   # load_slots usa SystemExit em lacuna circular
            return None, [f"pacote inválido: {type(e).__name__}: {e}"]

    def load(self):
        """Lê o pacote de novo. Com problema, mantém o que está carregado e devolve os problemas."""
        with self._loading:
            try:
                folder = self.pack_dir.resolve()
            except (OSError, RuntimeError) as e:
                pack, problems = None, [f"pacote inválido: {type(e).__name__}: {e}"]
            else:
                pack, problems = self._read(folder)
            if problems:
                log.warning("pacote recusado (%s): %s", self.pack_dir, "; ".join(problems))
                if self.pack is None:
                    self.problems = problems
                return problems
            self.pack, self.problems = pack, []
            log.info("pacote %s carregado", pack.version)
            return []

    @property
    def version(self):
        pack = self.pack
        return pack.version if pack else None


def create_app(pack_dir=None):
    service = JudgeService(pack_dir or os.environ.get("JUDGE_PACK") or PACKS / "current")

    @asynccontextmanager
    async def lifespan(_app):
        service.load()   # pacote inválido: fica de pé em 503, dizendo o motivo
        yield

    app = FastAPI(title="Fluency Lab: Judge", lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
    app.state.service = service

    @app.middleware("http")
    async def limit_body(request, call_next):
        # Antes de ler o corpo: áudio não chega nem a ficar na memória. Sem Content-Length, o tamanho não se confere.
        length = request.headers.get("content-length", "0")
        if "transfer-encoding" in request.headers or not length.isdigit() or int(length) > BODY_MAX_BYTES:
            return JSONResponse({"pack_version": service.version, "error": "body_too_large"}, status_code=413)
        return await call_next(request)

    @app.exception_handler(RequestValidationError)
    async def invalid_request(_request, error):
        # Sem o campo input do padrão do FastAPI, que devolveria a resposta do usuário.
        detail = [{"loc": list(e["loc"]), "type": e["type"], "msg": e["msg"]} for e in error.errors()]
        return JSONResponse({"pack_version": service.version, "error": "invalid_request", "detail": detail}, status_code=422)

    @app.post("/v1/judge")
    def judge(request: JudgeRequest):
        pack = service.pack
        if pack is None:
            return JSONResponse({"pack_version": None, "error": "no_pack", "problems": service.problems}, status_code=503)
        if request.item_id not in pack.items:
            return JSONResponse({"pack_version": pack.version, "error": "unknown_item"}, status_code=404)
        verdict = pack.judge(request.item_id, request.answer)
        return {"pack_version": pack.version, "result": verdict["result"], "hits": verdict["hits"], "review": verdict["review"]}

    @app.get("/v1/health")
    def health():
        pack = service.pack
        body = {"pack_version": pack.version if pack else None, "judge_code_sha256": service.code_sha256}
        if pack is None:
            return JSONResponse({"status": "unavailable", **body, "problems": service.problems}, status_code=503)
        return {"status": "ok", **body}

    @app.post("/v1/reload")
    def reload():
        problems = service.load()
        body = {"pack_version": service.version, "judge_code_sha256": service.code_sha256}
        if problems:
            return JSONResponse({"status": "rejected", **body, "problems": problems}, status_code=409)
        return {"status": "ok", **body}

    return app


app = create_app()
