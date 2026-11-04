"""Um codificador FLAC mínimo, só com a biblioteca padrão, para os testes e as fixtures do contrato de transcrição.

Só áudio sintético (silêncio e senoide), nunca voz (regra 1). Escreve subquadros CONSTANT (bloco com um valor só) e
VERBATIM (as amostras cruas), o que basta para um FLAC válido (RFC 9639). Os bytes não dependem de biblioteca nenhuma,
então as fixtures saem iguais em qualquer máquina, e o decodificador do serviço é conferido contra um codificador
independente dele.

Uso, de python/: uv run python tests/flac_writer.py [--check]   grava (ou só confere) as fixtures
"""

import hashlib
import math
import struct
import sys
from pathlib import Path

BLOCK_SIZE = 4096
FIXTURES = Path(__file__).resolve().parents[2] / "data/contracts/speech/fixtures"


def _crc_table(poly, width):
    top, mask = 1 << (width - 1), (1 << width) - 1
    table = []
    for byte in range(256):
        crc = byte << (width - 8)
        for _ in range(8):
            crc = ((crc << 1) ^ poly) if crc & top else (crc << 1)
        table.append(crc & mask)
    return table


_CRC8, _CRC16 = _crc_table(0x07, 8), _crc_table(0x8005, 16)


def crc8(data):
    crc = 0
    for byte in data:
        crc = _CRC8[crc ^ byte]
    return crc


def crc16(data):
    crc = 0
    for byte in data:
        crc = ((crc << 8) & 0xFFFF) ^ _CRC16[(crc >> 8) ^ byte]
    return crc


class _Bits:
    def __init__(self):
        self.value, self.size = 0, 0

    def put(self, value, bits):
        self.value = (self.value << bits) | (value & ((1 << bits) - 1))
        self.size += bits

    def to_bytes(self):
        pad = -self.size % 8
        return (self.value << pad).to_bytes((self.size + pad) // 8, "big")


def _coded_number(n):
    """O número do quadro no código do FLAC, parecido com o UTF-8 e com até 36 bits."""
    if n < 0x80:
        return bytes([n])
    for length in range(2, 8):
        if n < 1 << (5 * length + 1):
            break
    out = []
    for _ in range(length - 1):
        out.append(0x80 | (n & 0x3F))
        n >>= 6
    first = ((0xFF << (8 - length)) & 0xFF) | n
    return bytes([first, *reversed(out)])


def _samples(samples, bits, order):
    if bits == 16:
        return struct.pack(f"{'<' if order == 'little' else '>'}{len(samples)}h", *samples)
    return b"".join(s.to_bytes(bits // 8, order, signed=True) for s in samples)


def pcm_bytes(channels_samples, bits):
    """As amostras intercaladas, com sinal e little-endian: o que o MD5 do STREAMINFO cobre."""
    interleaved = [s for frame in zip(*channels_samples) for s in frame]
    return _samples(interleaved, bits, "little")


def streaminfo(sample_rate, channels, bits, total, md5, block_size=BLOCK_SIZE):
    bits_ = _Bits()
    bits_.put(block_size, 16)
    bits_.put(block_size, 16)
    bits_.put(0, 24)                 # tamanho mínimo do quadro: desconhecido
    bits_.put(0, 24)                 # máximo: desconhecido
    bits_.put(sample_rate, 20)
    bits_.put(channels - 1, 3)
    bits_.put(bits - 1, 5)
    bits_.put(total, 36)
    return bits_.to_bytes() + md5


def _block(kind, body, last):
    return bytes([(0x80 if last else 0) | kind]) + len(body).to_bytes(3, "big") + body


def vorbis_comment(comments):
    vendor = b"fluency-lab tests"
    body = struct.pack("<I", len(vendor)) + vendor + struct.pack("<I", len(comments))
    for comment in comments:
        data = comment.encode("utf-8")
        body += struct.pack("<I", len(data)) + data
    return body


def _frame(number, channels_samples, bits):
    size = len(channels_samples[0])
    header = _Bits()
    header.put(0b11111111111110, 14)
    header.put(0, 1)                 # reservado
    header.put(0, 1)                 # tamanho de bloco fixo
    header.put(0b0111, 4)            # o tamanho do bloco vem no fim do cabeçalho, em 16 bits
    header.put(0b0000, 4)            # a taxa vem do STREAMINFO
    header.put(len(channels_samples) - 1, 4)
    header.put(0b000, 3)             # os bits por amostra vêm do STREAMINFO
    header.put(0, 1)
    head = header.to_bytes() + _coded_number(number) + (size - 1).to_bytes(2, "big")
    head += bytes([crc8(head)])
    # Com 8, 16 ou 24 bits, cada subquadro fica alinhado no byte: um byte de cabeçalho e as amostras em big-endian.
    body = b""
    for samples in channels_samples:
        if all(s == samples[0] for s in samples):
            body += b"\x00" + _samples(samples[:1], bits, "big")   # CONSTANT
        else:
            body += b"\x02" + _samples(samples, bits, "big")       # VERBATIM
    frame = head + body
    return frame + crc16(frame).to_bytes(2, "big")


def encode(channels_samples, sample_rate=16000, bits=16, *, total=None, md5=None, comments=None, padding=0,
           block_size=BLOCK_SIZE):
    """Um FLAC com estas amostras (uma lista por canal; 8, 16 ou 24 bits). total e md5 trocam o que o STREAMINFO
    declara, para os testes de arquivo inconsistente; md5=b"" grava o MD5 zerado, que o FLAC lê como ausente.
    comments entra num VORBIS_COMMENT, e padding é o tamanho de um bloco PADDING."""
    assert bits in (8, 16, 24)
    count = len(channels_samples[0])
    if md5 is None:
        md5 = hashlib.md5(pcm_bytes(channels_samples, bits)).digest()
    elif md5 == b"":
        md5 = bytes(16)
    blocks = [streaminfo(sample_rate, len(channels_samples), bits, count if total is None else total, md5, block_size)]
    kinds = [0]
    if comments:
        blocks.append(vorbis_comment(comments))
        kinds.append(4)
    if padding:
        blocks.append(bytes(padding))
        kinds.append(1)
    out = b"fLaC" + b"".join(_block(kind, body, i == len(blocks) - 1) for i, (kind, body) in enumerate(zip(kinds, blocks)))
    for number, start in enumerate(range(0, count, block_size)):
        out += _frame(number, [samples[start:start + block_size] for samples in channels_samples], bits)
    return out


def silence(duration_ms, sample_rate=16000):
    return [0] * (duration_ms * sample_rate // 1000)


def sine(duration_ms, frequency=440, amplitude=0.25, sample_rate=16000, bits=16):
    peak = amplitude * ((1 << (bits - 1)) - 1)
    return [round(peak * math.sin(2 * math.pi * frequency * n / sample_rate))
            for n in range(duration_ms * sample_rate // 1000)]


def fixtures():
    """As fixtures do contrato: nome → bytes. Só silêncio e senoide. As recusadas pelo STREAMINFO são de silêncio,
    porque o conteúdo nem chega a ser lido."""
    return {
        "silence-1500ms.flac": encode([silence(1500)]),
        "sine-440hz-500ms.flac": encode([sine(500)]),
        "silence-60000ms.flac": encode([silence(60000)]),
        "silence-60001ms.flac": encode([silence(60001)]),
        "silence-500ms-44100hz.flac": encode([silence(500, sample_rate=44100)], sample_rate=44100),
        "silence-500ms-stereo.flac": encode([silence(500), silence(500)]),
        "silence-500ms-24bit.flac": encode([silence(500)], bits=24),
        "silence-1500ms-no-length.flac": encode([silence(1500)], total=0),
        "silence-1500ms-bad-md5.flac": encode([silence(1500)], md5=bytes(range(16))),
        "silence-1500ms-truncated.flac": encode([silence(1500)])[:-6],
    }


def main(argv):
    check = "--check" in argv
    wrong = []
    FIXTURES.mkdir(parents=True, exist_ok=True)
    for name, data in fixtures().items():
        path = FIXTURES / name
        if check:
            if not path.exists() or path.read_bytes() != data:
                wrong.append(name)
        else:
            path.write_bytes(data)
    if wrong:
        sys.exit(f"fixtures diferentes do gerador: {', '.join(wrong)}. Grave de novo com tests/flac_writer.py")
    print("fixtures conferidas" if check else f"{len(fixtures())} fixtures gravadas em {FIXTURES}")


if __name__ == "__main__":
    main(sys.argv[1:])
