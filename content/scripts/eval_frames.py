"""Mede os moldes da lição 1 na bateria de respostas (frame-battery.jsonl),
com os três resultados de frames.judge(): regras fixas antes dos moldes.

Uso: python3 content/scripts/eval_frames.py [--all] [--battery caminho.jsonl]
  --all      lista também as erradas que caem em "não reconhecido" (vão para a revisão)
  --battery  outra bateria no mesmo formato (por exemplo, a bateria cega)
"""

import json
import sys
from collections import Counter
from pathlib import Path

from frames import judge
from lint import Linter

PACK = Path(__file__).resolve().parent.parent / "packs" / "week-01"


def load_jsonl(path):
    return [json.loads(l) for l in path.read_text(encoding="utf-8").splitlines() if l.strip()]


def main():
    items = {i["id"]: i for i in load_jsonl(PACK / "items.jsonl") if i["type"] == "frame"}
    path = Path(sys.argv[sys.argv.index("--battery") + 1]) if "--battery" in sys.argv else PACK / "frame-battery.jsonl"
    battery = load_jsonl(path)
    linter = Linter()
    counts, lists = Counter(), {"correct": [], "wrong": [], "unrecognized": [], "conflict": []}
    for b in battery:
        item = items[b["id"]]
        result, hits, conflict = judge(item["frames"], b["answer"], linter, item.get("linters_off", ()))
        counts[(b["expected"], result)] += 1
        line = f"{b['id']}: {b['answer']}" + (f" ⟨{', '.join(h['rule_id'] for h in hits)}⟩" if hits else "")
        if b["expected"] == "correct" and result != "certo":
            lists["correct"].append(f"[{result}] {line}")
        elif b["expected"] == "wrong" and result == "certo":
            lists["wrong"].append(line)
        elif b["expected"] == "wrong" and result == "nao_reconhecido":
            lists["unrecognized"].append(line)
        if conflict:
            lists["conflict"].append(line)

    n_ok = sum(v for (e, _), v in counts.items() if e == "correct")
    n_bad = sum(v for (e, _), v in counts.items() if e == "wrong")
    print(f"Certas ({n_ok}): certo {counts['correct', 'certo']}, não reconhecido {counts['correct', 'nao_reconhecido']}, "
          f"errado {counts['correct', 'errado']} (falso positivo de regra fixa)")
    print(f"Erradas ({n_bad}): errado {counts['wrong', 'errado']} (regra fixa), "
          f"não reconhecido {counts['wrong', 'nao_reconhecido']} (revisão), certo {counts['wrong', 'certo']} (passam)")
    sections = [("Certas recusadas", "correct"), ("Erradas aceitas", "wrong"), ("Conflitos (regra fixa e molde)", "conflict")]
    if "--all" in sys.argv:
        sections.append(("Erradas não reconhecidas", "unrecognized"))
    for title, key in sections:
        if lists[key]:
            print(f"\n{title}:")
            for line in lists[key]:
                print(f"  {line}")


if __name__ == "__main__":
    main()
