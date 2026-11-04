"""O cabeçalho do FLAC (RFC 9639, bloco STREAMINFO), só com a biblioteca padrão.

Confere o formato do contrato antes de decodificar: 16 kHz, mono, 16 bits e o número de amostras declarado. Assim, a
duração é conhecida sem decodificar nada, e o áudio longo demais é recusado antes.
"""

import dataclasses

MAGIC = b"fLaC"
STREAMINFO, STREAMINFO_BYTES, INVALID_BLOCK = 0, 34, 127
# O formato do contrato (data/contracts/speech/v1.json, "audio").
FORMAT = {"sample_rate": 16000, "channels": 1, "bits_per_sample": 16}


class InvalidAudio(ValueError):
    """O corpo não é o FLAC do contrato. reason vai na resposta; expected e found, só nos campos do formato. Nunca
    leva nada do áudio."""

    def __init__(self, reason, expected=None, found=None):
        super().__init__(reason)
        self.reason, self.expected, self.found = reason, expected, found

    def as_dict(self):
        body = {"reason": self.reason}
        if self.expected is not None:
            body |= {"expected": self.expected, "found": self.found}
        return body


@dataclasses.dataclass(frozen=True)
class StreamInfo:
    sample_rate: int
    channels: int
    bits_per_sample: int
    total_samples: int   # 0: o arquivo não declara
    md5: bytes           # o MD5 das amostras; 16 bytes zerados: o arquivo não declara

    @property
    def duration_ms(self):
        """Em ms inteiros, arredondada para baixo."""
        return self.total_samples * 1000 // self.sample_rate


def read_streaminfo(data):
    """O STREAMINFO de um FLAC em bytes. InvalidAudio("not_flac") se o corpo não começa como FLAC, se o primeiro bloco
    não é um STREAMINFO ou se os blocos de metadados não cabem no corpo."""
    if data[:4] != MAGIC:
        raise InvalidAudio("not_flac")
    offset, info, last = 4, None, False
    while not last:
        if offset + 4 > len(data):
            raise InvalidAudio("not_flac")
        last, kind = bool(data[offset] & 0x80), data[offset] & 0x7F
        length = int.from_bytes(data[offset + 1:offset + 4], "big")
        offset += 4
        if kind == INVALID_BLOCK or offset + length > len(data):
            raise InvalidAudio("not_flac")
        if (kind == STREAMINFO) != (info is None) or (kind == STREAMINFO and length != STREAMINFO_BYTES):
            raise InvalidAudio("not_flac")   # um STREAMINFO só, e primeiro
        if info is None:
            info = _parse(data[offset:offset + length])
        offset += length
    return info


def _parse(block):
    # Bytes 0 a 9: tamanhos de bloco e de quadro, que a conferência não usa. Depois, 64 bits: taxa (20), canais - 1
    # (3), bits por amostra - 1 (5) e número de amostras (36). Por fim, o MD5.
    bits = int.from_bytes(block[10:18], "big")
    return StreamInfo(sample_rate=bits >> 44, channels=((bits >> 41) & 0x7) + 1,
                      bits_per_sample=((bits >> 36) & 0x1F) + 1, total_samples=bits & ((1 << 36) - 1),
                      md5=bytes(block[18:34]))


def check_format(info):
    """InvalidAudio se o arquivo não é 16 kHz, mono e 16 bits, ou se não declara o número de amostras."""
    found = {"sample_rate": info.sample_rate, "channels": info.channels, "bits_per_sample": info.bits_per_sample}
    for name, expected in FORMAT.items():
        if found[name] != expected:
            raise InvalidAudio(name, expected, found[name])
    if info.total_samples == 0:
        raise InvalidAudio("unknown_length")
