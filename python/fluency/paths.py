"""Caminhos do repositório, num lugar só (estrutura em docs/08-construcao-do-app.md)."""

import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# FLUENCY_DATA aponta para um pacote de conteúdo, que espelha data/ (docs/03, "Conteúdo"). Lido na importação.
DATA = Path(os.environ.get("FLUENCY_DATA") or ROOT / "data").resolve()   # commitado
CONTENT = DATA / "content"                # material: lições, regras, regras fixas, moldes, contrações
GOLDEN_SET = DATA / "golden-set"          # conjunto de referência
PIPELINE = DATA / "pipeline"              # fontes, catálogos e manifesto dos downloads
REMINDERS = DATA / "reminders"            # lembretes provisórios (.ics)
CMUDICT = DATA / "cmudict" / "cmudict.dict"
CONTRACTS = DATA / "contracts"            # contratos em JSON compartilhados com o Elixir

TMP = ROOT / "tmp"                        # descartável, fora do git
DOWNLOADS = TMP / "downloads"             # baixados de novo pelo manifesto
LOGS = TMP / "logs"
PACKS = TMP / "packs"                     # pacotes de conteúdo gerados (make_pack)
