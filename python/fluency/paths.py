"""Caminhos do repositório, num lugar só (estrutura em docs/08-construcao-do-app.md)."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

DATA = ROOT / "data"                      # commitado
CONTENT = DATA / "content"                # material: lições, regras, regras fixas, moldes, contrações
GOLDEN_SET = DATA / "golden-set"          # conjunto de referência
PIPELINE = DATA / "pipeline"              # fontes, catálogos e manifesto dos downloads
REMINDERS = DATA / "reminders"            # lembretes provisórios (.ics)
CMUDICT = DATA / "cmudict" / "cmudict.dict"

TMP = ROOT / "tmp"                        # descartável, fora do git
DOWNLOADS = TMP / "downloads"             # baixados de novo pelo manifesto
LOGS = TMP / "logs"
