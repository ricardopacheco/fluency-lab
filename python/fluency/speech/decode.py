"""As amostras do FLAC, pelo soundfile (libsndfile), em memória: o áudio nunca vai para um arquivo temporário.

A libsndfile recusa quadro com CRC errado e arquivo truncado, mas não confere o MD5 do STREAMINFO. Por isso o MD5 e o
número de amostras são conferidos aqui.
"""

import dataclasses
import hashlib
import io

import soundfile

from fluency.speech.streaminfo import FORMAT, InvalidAudio

SUBTYPE = "PCM_16"


@dataclasses.dataclass(frozen=True)
class Audio:
    """O áudio decodificado: Int16 com sinal, little-endian, mono, na taxa do contrato. As amostras ficam fora do repr."""

    samples: bytes = dataclasses.field(repr=False)
    sample_rate: int
    duration_ms: int
    samples_sha256: str   # o sha256 de samples: identifica o áudio, seja qual for a compressão do FLAC


def decode(data, info):
    """O Audio de um FLAC cujo STREAMINFO (info) já passou por check_format. InvalidAudio("corrupt") se o decodificador
    falha ou se o número de amostras não é o declarado; InvalidAudio("md5_mismatch") se o MD5 declarado não confere."""
    try:
        with soundfile.SoundFile(io.BytesIO(data)) as f:
            if (f.samplerate, f.channels, f.subtype) != (FORMAT["sample_rate"], FORMAT["channels"], SUBTYPE):
                raise InvalidAudio("corrupt")
            samples = f.read(dtype="int16")
    except InvalidAudio:
        raise
    except Exception:   # bytes de fora: a mensagem do decodificador não vai adiante
        raise InvalidAudio("corrupt") from None
    pcm = samples.astype("<i2").tobytes()
    if len(samples) != info.total_samples:
        raise InvalidAudio("corrupt")
    if any(info.md5) and hashlib.md5(pcm, usedforsecurity=False).digest() != info.md5:
        raise InvalidAudio("md5_mismatch")
    return Audio(pcm, info.sample_rate, info.duration_ms, hashlib.sha256(pcm).hexdigest())
