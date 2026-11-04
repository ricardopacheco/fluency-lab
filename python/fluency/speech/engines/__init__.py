"""Os motores de transcrição: o ponto de encaixe dos modelos (docs/07, item 62).

Um motor tem:
- origin: "local" (os modelos, na rede de casa) ou "fake" (o roteirizado, só no desenvolvimento e nos testes);
- models: o Model de cada papel de ROLES;
- uses_script: se lê o roteiro do pedido (só o falso);
- config(): o que identifica os modelos e a configuração deles, em JSON, que vira o config_sha256;
- transcribe(role, audio, script): as palavras (words.Word) daquele papel, com os tempos em ms inteiros.

O load() de cada módulo carrega o motor e pode demorar. Os modelos reais entram na fatia 3, como mais uma linha de
ENGINES, num módulo desta pasta.
"""

import dataclasses
import hashlib
import importlib
import importlib.util
import json

ROLES = ("display", "proof")
ENGINES = {"scripted": "fluency.speech.engines.scripted"}


@dataclasses.dataclass(frozen=True)
class Model:
    name: str
    time_step_ms: int   # a resolução dos tempos das palavras deste modelo

    def as_dict(self):
        return {"model": self.name, "time_step_ms": self.time_step_ms}


def available(name):
    """Se o motor existe e está nesta instalação (o roteirizado fica fora da imagem)."""
    return name in ENGINES and importlib.util.find_spec(ENGINES[name]) is not None


def load(name):
    return importlib.import_module(ENGINES[name]).load()


def describe(engine):
    """O que identifica o motor numa resposta: a origem, o config_sha256 e o modelo de cada papel."""
    config = json.dumps(engine.config(), sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return {"origin": engine.origin, "config_sha256": hashlib.sha256(config.encode("utf-8")).hexdigest(),
            "models": {role: engine.models[role].as_dict() for role in ROLES}}
