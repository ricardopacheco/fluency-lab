"""O que os testes da transcrição dividem: o contrato, as fixtures, o cabeçalho do roteiro e os motores de teste.

Só áudio sintético (silêncio e senoide), nunca voz (regra 1).
"""

import base64
import contextlib
import json
import threading
import time

from fastapi.testclient import TestClient

from conftest import ROOT
from fluency.services.speech import create_app
from fluency.speech import engines
from fluency.speech.engines.scripted import ScriptedEngine
from fluency.speech.words import Word

CONTRACT = json.loads((ROOT / "data/contracts/speech/v1.json").read_text(encoding="utf-8"))
FIXTURES = ROOT / "data/contracts/speech/fixtures"
SENTINEL = "Xylophone-sentinel-speech"
LOAD_PROBLEM = "modelo ausente"


def fixture(name):
    return (FIXTURES / name).read_bytes()


def encode_script(value):
    """O X-Fake-Transcript como o Elixir monta: o JSON em UTF-8, em base64url, sem o = do fim."""
    text = json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    return base64.urlsafe_b64encode(text.encode("utf-8")).decode("ascii").rstrip("=")


def script_header(display="She works at home.", proof="She work at home.", **extra):
    return encode_script({"display": display, "proof": proof, **extra})


def post(client, body, header=None, content_type="audio/flac", **script):
    headers = {"content-type": content_type}
    if header is None:
        header = script_header(**script)
    if header is not False:
        headers["x-fake-transcript"] = header
    return client.post("/v1/transcribe", content=body, headers=headers)


@contextlib.contextmanager
def running(engine_name="scripted", limits=None, loader=engines.load, wait=True):
    """O serviço de pé no TestClient. wait: espera o motor terminar de carregar, dando certo ou não."""
    with TestClient(create_app(engine_name, limits, loader)) as client:
        if wait:
            assert client.app.state.service.settled.wait(10)
        yield client


class FailingEngine(ScriptedEngine):
    """Carrega, mas falha ao transcrever, com a fala na mensagem do erro."""

    def transcribe(self, role, audio, script):
        raise RuntimeError(f"falhou em {SENTINEL}")


class WordsEngine(ScriptedEngine):
    """Devolve as palavras dadas, sem conferir nada: para a regra das palavras no serviço."""

    def __init__(self, words):
        self.words = words

    def transcribe(self, role, audio, script):
        return list(self.words)


class SlowEngine(ScriptedEngine):
    """Conta quantas transcrições rodam ao mesmo tempo."""

    def __init__(self, seconds=0.05):
        self.seconds, self.active, self.peak = seconds, 0, 0
        self._guard = threading.Lock()

    def transcribe(self, role, audio, script):
        with self._guard:
            self.active += 1
            self.peak = max(self.peak, self.active)
        time.sleep(self.seconds)
        with self._guard:
            self.active -= 1
        return super().transcribe(role, audio, script)


def loader_of(engine):
    return lambda _name: engine


def failing_loader(_name):
    raise OSError(LOAD_PROBLEM)


def word(text, start, end):
    return Word(text, start, end)
