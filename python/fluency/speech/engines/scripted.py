"""O motor roteirizado: o serviço falso do desenvolvimento e dos testes de integração (docs/07, item 62).

O áudio é conferido e decodificado de verdade, como no motor real, mas o texto vem do roteiro do pedido (o cabeçalho
X-Fake-Transcript, lido pela camada HTTP). Os tempos são determinísticos: as palavras dividem a duração em partes
iguais, sem pausas, nos múltiplos de TIME_STEP_MS. Responde com origin "fake", fica fora da imagem e fora do
speech_code_sha256.
"""

from fluency.speech.engines import Model
from fluency.speech.words import Word

TIME_STEP_MS = 10
MODELS = {"display": Model("scripted-display", TIME_STEP_MS), "proof": Model("scripted-proof", TIME_STEP_MS)}


class ScriptedEngine:
    origin = "fake"
    uses_script = True
    models = MODELS

    def config(self):
        return {"engine": "scripted", "models": {role: model.as_dict() for role, model in self.models.items()}}

    def transcribe(self, role, audio, script):
        return timed(script[role].split(), audio.duration_ms)


def timed(words, duration_ms, step=TIME_STEP_MS):
    """Cada palavra numa parte igual da duração, com as bordas arredondadas para baixo no passo."""
    def edge(k):
        return k * duration_ms // len(words) // step * step

    return [Word(word, edge(i), edge(i + 1)) for i, word in enumerate(words)]


def load():
    return ScriptedEngine()
