"""Retrato do julgamento: o que o normalizador, as regras fixas e os moldes respondem hoje.

Grava data/contracts/judge/snapshot.jsonl, um caso por linha, para que nenhuma mudança no código ou nas
listas altere um resultado sem que se perceba. Depois de uma mudança intencional, rode --write e confira
o diff no git. É o lado Python dos contratos com o Elixir (docs/08).

Casos (campo "kind"):
  battery      cada resposta das baterias de moldes
  form         cada forma dos itens: accepted, model_answer e examples
  linter_test  cada frase dos testes das regras fixas
  golden       cada frase do conjunto de referência: text e accepted
  judge_item   o que judge_item() responde: as baterias nos itens frame e, em cada item, formas aceitas,
               hesitações, vazio, resposta fora da lista e regra fixa

Só lê texto de data/ (nunca áudio, nunca storage/). As baterias e o conjunto de referência não entram no
pacote de conteúdo: rode sobre data/, sem FLUENCY_DATA.

Uso, da raiz do repositório: PYTHONPATH=python python3 -B -m fluency.judge.snapshot (--write | --check)
"""

import argparse
import json
from collections import Counter

from fluency.judge.frames import judge, via_open_slot
from fluency.judge.item import ELLIPSIS, judge_item
from fluency.judge.lint import Linter
from fluency.judge.normalize import normalize
from fluency.paths import CONTENT, CONTRACTS, DATA, GOLDEN_SET

SNAPSHOT = CONTRACTS / "judge" / "snapshot.jsonl"
MAX_SHOWN = 20


def _load_jsonl(path):
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def _lessons():
    return sorted(path.parent for path in CONTENT.glob("packs/*/items.jsonl"))


def _judged(item, answer, linter):
    """O que frames.judge() responde, nos campos do retrato."""
    result, hits, conflict = judge(item["frames"], answer, linter, item.get("linters_off", ()))
    return {"result": result, "hits": hits, "conflict": conflict,
            "open_slot": result == "certo" and via_open_slot(item["frames"], answer)}


def battery_cases(lesson, linter):
    frames = {i["id"]: i for i in _load_jsonl(lesson / "items.jsonl") if i["type"] == "frame"}
    for path in sorted(lesson.glob("frame-battery*.jsonl")):
        for row in _load_jsonl(path):
            yield {"kind": "battery", "source": f"{lesson.name}/{path.stem}", "id": row["id"], "expected": row["expected"],
                   "text": row["answer"], "normalized": normalize(row["answer"]), **_judged(frames[row["id"]], row["answer"], linter)}


def form_cases(lesson, linter):
    for item in _load_jsonl(lesson / "items.jsonl"):
        forms = [("accepted", s) for s in item.get("accepted", [])]
        forms += [("model_answer", item["model_answer"])] if "model_answer" in item else []
        forms += [("examples", s) for s in item.get("examples", [])]
        for field, text in forms:
            case = {"kind": "form", "source": lesson.name, "id": item["id"], "field": field, "text": text, "normalized": normalize(text)}
            yield case | (_judged(item, text, linter) if item["type"] == "frame" else {"hits": linter.check(text)})


def linter_test_cases(linter):
    for rule in linter.rules:
        for expect, sentences in sorted(rule.get("tests", {}).items()):
            for text in sentences:
                yield {"kind": "linter_test", "id": rule["id"], "expect": expect, "text": text, "hits": linter.check(text)}


def golden_cases(linter):
    for item in _load_jsonl(GOLDEN_SET / "items.jsonl"):
        for field, text in [("text", item["text"])] + [("accepted", s) for s in item["accepted"]]:
            yield {"kind": "golden", "id": item["id"], "field": field, "text": text, "normalized": normalize(text), "hits": linter.check(text)}


def _judge_item_case(lesson, item, variant, text, linter):
    return {"kind": "judge_item", "source": lesson, "id": item["id"], "type": item["type"], "variant": variant, "text": text,
            **judge_item(item, text, linter)}


def judge_item_cases(lesson, linter):
    items = _load_jsonl(lesson / "items.jsonl")
    frames = {i["id"]: i for i in items if i["type"] == "frame"}
    for path in sorted(lesson.glob("frame-battery*.jsonl")):
        for row in _load_jsonl(path):
            yield _judge_item_case(f"{lesson.name}/{path.stem}", frames[row["id"]], "battery", row["answer"], linter)
    for item in items:
        forms = [("accepted", s) for s in item.get("accepted", [])]
        forms += [("model_answer", item["model_answer"])] if "model_answer" in item else []
        forms += [("examples", s) for s in item.get("examples", [])]
        for field, text in forms:
            yield _judge_item_case(lesson.name, item, field, text, linter)
            if ELLIPSIS in text:
                yield _judge_item_case(lesson.name, item, "ellipsis_filled", text.replace(ELLIPSIS, "the deadline is Friday"), linter)
        first, *rest = forms[0][1].split(" ", 1)
        probes = [("hesitation_start", f"Um, {forms[0][1]}"), ("hesitation_middle", " ".join([first, "uh", *rest])),
                  ("empty", ""), ("only_hesitation", "Um, uh."), ("off_list", "Banana banana banana."),
                  ("rule", "Um, he work from home.")]
        for variant, text in probes:
            yield _judge_item_case(lesson.name, item, variant, text, linter)


def build():
    """As linhas do retrato: sem data, sem caminho absoluto e sempre na mesma ordem."""
    if not (GOLDEN_SET / "items.jsonl").exists():
        raise SystemExit(f"{DATA} não tem o conjunto de referência: o retrato roda sobre data/, sem FLUENCY_DATA.")
    linter = Linter()
    cases = []
    for lesson in _lessons():
        cases += battery_cases(lesson, linter)
        cases += form_cases(lesson, linter)
    cases += linter_test_cases(linter)
    cases += golden_cases(linter)
    for lesson in _lessons():
        cases += judge_item_cases(lesson, linter)   # no fim: um tipo novo só acrescenta linhas ao retrato
    return [json.dumps(case, ensure_ascii=False, separators=(",", ":")) for case in cases]


def differences(current, recorded):
    """(só no gravado, só no atual), na ordem de cada lista."""
    recorded_set, current_set = set(recorded), set(current)
    return [l for l in recorded if l not in current_set], [l for l in current if l not in recorded_set]


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--write", action="store_true", help="grava o retrato")
    action.add_argument("--check", action="store_true", help="compara com o retrato gravado; sai com 1 se mudou")
    args = parser.parse_args()

    current = build()
    counts = dict(Counter(json.loads(line)["kind"] for line in current))
    if args.write:
        SNAPSHOT.parent.mkdir(parents=True, exist_ok=True)
        SNAPSHOT.write_text("\n".join(current) + "\n", encoding="utf-8")
        print(f"Retrato gravado: {len(current)} casos, {counts}")
        return

    if not SNAPSHOT.exists():
        raise SystemExit(f"{SNAPSHOT} não existe: grave com --write.")
    recorded = SNAPSHOT.read_text(encoding="utf-8").splitlines()
    if current == recorded:
        print(f"OK: igual ao retrato, {len(current)} casos, {counts}")
        return
    removed, added = differences(current, recorded)
    print(f"O julgamento mudou: {len(removed)} linha(s) saíram e {len(added)} entraram (ou a ordem mudou).")
    for sign, lines in (("-", removed), ("+", added)):
        for line in lines[:MAX_SHOWN]:
            print(f"{sign} {line}")
        if len(lines) > MAX_SHOWN:
            print(f"{sign} ... e mais {len(lines) - MAX_SHOWN}")
    raise SystemExit(1)


if __name__ == "__main__":
    main()
