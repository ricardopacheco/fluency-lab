"""Um pacote de conteúdo carregado de uma pasta, sem estado global (docs/03, "Conteúdo"; docs/07, item 53).

Cada Pack tem as próprias lacunas, regras fixas e itens, e nada dele muda depois de pronto; trocar de pacote é
trocar de objeto. A pasta é resolvida uma vez: se o link current mudar no meio, a leitura continua na versão que
abriu, e as pastas de versão não mudam depois de geradas. Quem confere os checksums é o make_pack.verify_pack.
"""

import json
from pathlib import Path

from fluency.judge.frames import Frames
from fluency.judge.item import TYPES, judge_item
from fluency.judge.lint import Linter


class PackError(ValueError):
    """O pacote não serve para julgar."""


def _load_items(folder):
    files = sorted(folder.glob("content/packs/*/items.jsonl"))
    if not files:
        raise PackError("nenhuma lição em content/packs/")
    items = {}
    for path in files:
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            item = json.loads(line)
            if item["id"] in items:
                raise PackError(f"{item['id']} aparece duas vezes")
            if item["type"] not in TYPES:
                raise PackError(f"{item['id']}: tipo desconhecido {item['type']!r}")
            if item.get("status") != "reviewed":
                raise PackError(f"{item['id']} está em {item.get('status')!r}, não em 'reviewed'")
            if not item.get("frames" if item["type"] == "frame" else "accepted"):
                raise PackError(f"{item['id']}: {item['type']} sem formas para comparar")
            items[item["id"]] = item
    return items


class Pack:
    def __init__(self, folder):
        folder = Path(folder).resolve()
        manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
        self.version = manifest["version"]
        self.judge_code_sha256 = manifest["judge_code_sha256"]
        self.linter = Linter(folder / "content" / "linters", cmudict=folder / "cmudict" / "cmudict.dict")
        self.frames = Frames(folder / "content" / "frames" / "slots.json")
        self.items = _load_items(folder)
        # Aqui, e não na primeira resposta: molde quebrado recusa o pacote antes de julgar.
        for item in self.items.values():
            for frame in item.get("frames", ()):
                self.frames.compile(frame)
                self.frames.compile(frame, closed=True)

    def judge(self, item_id, answer):
        """O judge_item() do item. KeyError se o item não está no pacote."""
        return judge_item(self.items[item_id], answer, self.linter, self.frames)
