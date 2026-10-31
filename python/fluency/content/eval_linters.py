"""Avalia as regras fixas:

1. Testes próprios de cada regra (tests.hit / tests.miss) e tipo de erro dentro da
   taxonomia do conjunto de referência.
2. Conjunto de referência: nenhuma regra pode disparar em frase correta
   (nem nas variantes de "accepted"); mede quantos erros cada regra pega.
3. Opcional (--scan N): roda em N frases em inglês do Tatoeba, quase todas
   corretas. Cada disparo ali é um candidato a falso positivo.

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.content.eval_linters [--scan 200000] [--report caminho.md]
"""

import argparse
import bz2
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

from fluency.golden_set.common import load_taxonomy
from fluency.judge.lint import Linter
from fluency.paths import DOWNLOADS, GOLDEN_SET, ROOT

GOLDEN = GOLDEN_SET / "items.jsonl"
TATOEBA = DOWNLOADS / "tier1" / "tatoeba" / "eng_sentences.tsv.bz2"


def self_tests(linter):
    failures = []
    for rule in linter.rules:
        for sentence in rule.get("tests", {}).get("hit", []):
            if not any(h["linter"] == rule["id"] for h in linter.check(sentence)):
                failures.append(f"{rule['id']}: deveria disparar em {sentence!r}")
        for sentence in rule.get("tests", {}).get("miss", []):
            if any(h["linter"] == rule["id"] for h in linter.check(sentence)):
                failures.append(f"{rule['id']}: não deveria disparar em {sentence!r}")
    return failures


def type_failures(linter, error_types):
    return [f"{rule['id']}: tipo {rule['type']!r} fora da taxonomia do conjunto de referência"
            for rule in linter.rules if rule["type"] not in error_types]


def golden(linter):
    items = [json.loads(l) for l in GOLDEN.read_text(encoding="utf-8").splitlines() if l.strip()]
    false_positives, caught, wrong_type, missed = [], [], [], []
    per_linter = defaultdict(Counter)
    error_items = 0
    for item in items:
        correct_sentences = list(item["accepted"]) if item.get("errors") else [item["text"], *item["accepted"]]
        for sentence in dict.fromkeys(correct_sentences):
            for hit in linter.check(sentence):
                false_positives.append((item["id"], sentence, hit))
                per_linter[hit["linter"]]["fp"] += 1
        if item.get("errors"):
            error_items += 1
            hits = linter.check(item["text"])
            gold_types = {e["type"] for e in item["errors"]}
            if not hits:
                missed.append((item["id"], item["text"]))
            if hits:
                caught.append(item["id"])
                for hit in hits:
                    per_linter[hit["linter"]]["tp" if hit["type"] in gold_types else "type_mismatch"] += 1
                    if hit["type"] not in gold_types:
                        wrong_type.append((item["id"], item["text"], hit, sorted(gold_types)))
    return {"false_positives": false_positives, "caught": caught, "error_items": error_items,
            "wrong_type": wrong_type, "missed": missed, "per_linter": per_linter}


def scan(linter, limit, samples=6):
    if not TATOEBA.exists():
        return None
    counts, examples, total = Counter(), defaultdict(list), 0
    with bz2.open(TATOEBA, "rt", encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3:
                continue
            total += 1
            for hit in linter.check(parts[2]):
                counts[hit["linter"]] += 1
                if len(examples[hit["linter"]]) < samples:
                    examples[hit["linter"]].append((parts[0], parts[2], hit["span"]))
            if total >= limit:
                break
    return {"total": total, "counts": counts, "examples": examples}


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--scan", type=int, default=0)
    parser.add_argument("--report")
    args = parser.parse_args()

    linter = Linter()
    lines = [f"# Avaliação das regras fixas ({len(linter.rules)} regras)", ""]

    failures = self_tests(linter) + type_failures(linter, load_taxonomy()["error_types"])
    lines += [f"## Testes próprios: {'OK' if not failures else f'{len(failures)} falha(s)'}", ""]
    lines += [f"- {f}" for f in failures]

    g = golden(linter)
    lines += ["", "## Conjunto de referência", "",
              f"- Falsos positivos em frases corretas: **{len(g['false_positives'])}**",
              f"- Frases com erro pegas: **{len(g['caught'])}/{g['error_items']}**",
              f"- Pegas com tipo diferente do gabarito: {len(g['wrong_type'])}", ""]
    for item_id, sentence, hit in g["false_positives"]:
        lines.append(f"- FP {item_id}: {sentence!r} → {hit['linter']} ({hit['span']!r})")
    for item_id, sentence, hit, gold in g["wrong_type"]:
        lines.append(f"- tipo {item_id}: {sentence!r} → {hit['linter']} ({hit['type']}; gabarito: {', '.join(gold)})")
    lines += ["", "### Erros que nenhuma regra fixa pega (ficam para o LLM)", ""]
    lines += [f"- {item_id}: {text}" for item_id, text in g["missed"]]

    if args.scan:
        s = scan(linter, args.scan)
        if s is None:
            lines += ["", "## Tatoeba: arquivo ainda não baixado"]
        else:
            lines += ["", f"## Tatoeba: {s['total']} frases", "",
                      "Cada disparo é um candidato a falso positivo (o Tatoeba é quase todo correto, mas não 100%).", "",
                      "| Regra | Disparos | Por milhão | Exemplos |", "|---|---|---|---|"]
            for rule_id, count in s["counts"].most_common():
                sample = "<br>".join(f"#{i}: {t.replace('|', '/')} ⟨{span}⟩" for i, t, span in s["examples"][rule_id])
                lines.append(f"| {rule_id} | {count} | {count * 1_000_000 // s['total']} | {sample} |")

    report = "\n".join(lines) + "\n"
    print(report)
    if args.report:
        Path(args.report).write_text(report, encoding="utf-8")
    sys.exit(1 if failures or g["false_positives"] else 0)


if __name__ == "__main__":
    main()
