"""O núcleo da transcrição (docs/05; docs/07, item 62): do FLAC às duas transcrições, com o tempo de cada palavra.

O serviço HTTP (fluency.services.speech) e o benchmark chamam transcribe.transcribe(). A camada HTTP fica fora daqui
e fora do speech_code_sha256, como a do julgamento.

- streaminfo: o cabeçalho do FLAC, só com a biblioteca padrão;
- decode: as amostras, pelo soundfile, em memória, com o MD5 conferido aqui;
- words: a regra das palavras e o texto;
- transcribe: o caminho todo, com uma transcrição por vez;
- engines: o ponto de encaixe dos motores. Hoje, só o roteirizado (scripted), que fica fora da imagem.
"""

import hashlib
from pathlib import Path

SPEECH_DIR = Path(__file__).resolve().parent
# O motor roteirizado só serve ao desenvolvimento e aos testes, responde com origin "fake" e fica fora da imagem.
# Fica fora do hash para o código real ter o mesmo speech_code_sha256 com ele e sem ele.
NOT_SPEECH_CODE = {"engines/scripted.py"}


def speech_code_digest(folder=SPEECH_DIR):
    """O hash do código que muda a transcrição ou as palavras: todo *.py desta pasta e das subpastas, pelo caminho
    relativo, menos NOT_SPEECH_CODE. A pasta só tem *.py (um teste confere), para nada mudar o resultado sem mudar o
    hash."""
    folder = Path(folder)
    sources = sorted(p.relative_to(folder).as_posix() for p in folder.rglob("*.py")
                     if "__pycache__" not in p.relative_to(folder).parts)
    lines = "".join(f"{rel}\0{hashlib.sha256((folder / rel).read_bytes()).hexdigest()}\n"
                    for rel in sources if rel not in NOT_SPEECH_CODE)
    return hashlib.sha256(lines.encode("utf-8")).hexdigest()
