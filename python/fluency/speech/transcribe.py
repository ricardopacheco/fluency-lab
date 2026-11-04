"""Do FLAC às duas transcrições: o caminho que o serviço HTTP e o benchmark chamam (docs/07, item 62).

Confere o STREAMINFO, recusa o áudio longo demais antes de decodificar, decodifica fora do lock e chama o motor para
os dois papéis dentro dele. Assim, sai uma transcrição por vez, porque os modelos dividem os núcleos do processador.
"""

import contextlib
import dataclasses
import time

from fluency.speech.decode import Audio, decode
from fluency.speech.engines import ROLES
from fluency.speech.streaminfo import check_format, read_streaminfo
from fluency.speech.words import fit_words, text_of


class AudioTooLong(ValueError):
    def __init__(self, duration_ms, max_duration_ms):
        super().__init__(f"{duration_ms} ms, acima de {max_duration_ms} ms")
        self.duration_ms, self.max_duration_ms = duration_ms, max_duration_ms


class TranscriptionFailed(RuntimeError):
    """O motor falhou ou devolveu palavras fora da regra. Leva só o papel e o tipo do erro, nunca a mensagem dele, que
    pode trazer o texto."""

    def __init__(self, role, cause):
        super().__init__(f"{role}: {cause}")
        self.role, self.cause = role, cause


@dataclasses.dataclass(frozen=True)
class Transcription:
    model: str
    words: tuple = dataclasses.field(repr=False)   # a fala fica fora do repr
    time_step_ms: int

    @property
    def text(self):
        return text_of(self.words)

    def as_dict(self):
        return {"model": self.model, "text": self.text, "words": [w.as_dict() for w in self.words],
                "time_step_ms": self.time_step_ms}


@dataclasses.dataclass(frozen=True)
class Result:
    audio: Audio
    display: Transcription
    proof: Transcription
    timing_ms: dict   # decode, queue (a espera pelo lock), display, proof e total, em ms inteiros

    def as_dict(self):
        return {"audio": {"duration_ms": self.audio.duration_ms, "samples_sha256": self.audio.samples_sha256},
                "display": self.display.as_dict(), "proof": self.proof.as_dict(), "timing_ms": dict(self.timing_ms)}


def read_audio(data, max_duration_ms):
    """O áudio conferido e decodificado. InvalidAudio, ou AudioTooLong antes de decodificar."""
    info = read_streaminfo(data)
    check_format(info)
    if info.duration_ms > max_duration_ms:
        raise AudioTooLong(info.duration_ms, max_duration_ms)
    return decode(data, info)


def transcribe(data, engine, *, max_duration_ms, script=None, lock=None):
    """As duas transcrições de um FLAC (Result). script é o roteiro do motor falso ({"display": ..., "proof": ...});
    lock, se vier, segura só a parte do motor. InvalidAudio, AudioTooLong ou TranscriptionFailed."""
    started = time.perf_counter()
    audio = read_audio(data, max_duration_ms)
    decoded = time.perf_counter()
    timing = {"decode": _ms(decoded - started)}
    with lock if lock is not None else contextlib.nullcontext():
        timing["queue"] = _ms(time.perf_counter() - decoded)
        transcriptions = {}
        for role in ROLES:
            begin = time.perf_counter()
            transcriptions[role] = _run(engine, role, audio, script)
            timing[role] = _ms(time.perf_counter() - begin)
    timing["total"] = _ms(time.perf_counter() - started)
    return Result(audio, transcriptions["display"], transcriptions["proof"], timing)


def _run(engine, role, audio, script):
    model = engine.models[role]
    try:
        words = fit_words(engine.transcribe(role, audio, script), audio.duration_ms)
    except Exception as e:   # from None: a mensagem do motor não aparece em traceback nenhum
        raise TranscriptionFailed(role, type(e).__name__) from None
    return Transcription(model.name, tuple(words), model.time_step_ms)


def _ms(seconds):
    return round(seconds * 1000)
