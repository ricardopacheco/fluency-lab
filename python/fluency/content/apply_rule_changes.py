"""Aplica um arquivo de adjudicação à biblioteca de regras.

Uso, da raiz do repositório:
  PYTHONPATH=python python3 -m fluency.content.apply_rule_changes data/content/rules/verification/changes-v0.2.json \
       [--sources data/content/rules/verification/batch-*.md]

O arquivo de mudanças tem "changes" (por id: set, append_en, append_pt,
add_wrong, add_examples, drop), "new" (regras novas) e "set_all" (campos
aplicados a todas as regras depois das outras mudanças). Com --sources, as URLs
citadas na linha de cada regra nos relatórios de verificação se somam ao campo
"sources" (as já existentes primeiro, sem repetir, no máximo 4).
"""

import argparse
import json
import re
import sys
from pathlib import Path

from fluency.paths import CONTENT

ROOT = CONTENT
RULES_PATH = ROOT / "rules" / "rules.jsonl"
KEY_ORDER = ["id", "category", "title", "cefr", "week", "rule_en", "rule_pt", "reminder", "examples", "wrong",
             "status", "notes", "sources"]
URL = re.compile(r"https?://[^\s|)<>\]]+")


def sources_from_reports(paths):
    found = {}
    for path in paths:
        for line in Path(path).read_text(encoding="utf-8").splitlines():
            match = re.match(r"\|\s*([A-Z]-[A-Z0-9-]+)\s*\|", line)
            if not match:
                continue
            urls = [u.rstrip(".,;") for u in URL.findall(line)]
            found.setdefault(match.group(1), [])
            for url in urls:
                if url not in found[match.group(1)]:
                    found[match.group(1)].append(url)
    return found


def apply(rule, change):
    for field, value in change.get("set", {}).items():
        rule[field] = value
    for field, key in (("rule_en", "append_en"), ("rule_pt", "append_pt")):
        if key in change:
            rule[field] = rule[field].rstrip() + " " + change[key]
    rule["wrong"] = rule.get("wrong", []) + change.get("add_wrong", [])
    rule["examples"] = rule.get("examples", []) + change.get("add_examples", [])
    for field in change.get("drop", []):
        rule.pop(field, None)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("changes")
    parser.add_argument("--sources", nargs="*", default=[])
    args = parser.parse_args()

    spec = json.loads(Path(args.changes).read_text(encoding="utf-8"))
    rules = [json.loads(l) for l in RULES_PATH.read_text(encoding="utf-8").splitlines() if l.strip()]
    by_id = {r["id"]: r for r in rules}

    unknown = [rid for rid in spec.get("changes", {}) if rid not in by_id]
    clash = [r["id"] for r in spec.get("new", []) if r["id"] in by_id]
    if unknown or clash:
        sys.exit(f"ids desconhecidos: {unknown} | ids novos que já existem: {clash}")

    for rid, change in spec.get("changes", {}).items():
        apply(by_id[rid], change)
    rules += spec.get("new", [])

    if args.sources:
        for rid, urls in sources_from_reports(args.sources).items():
            if rid in by_id and urls:
                merged = list(dict.fromkeys(by_id[rid].get("sources", []) + urls))
                by_id[rid]["sources"] = merged[:4]
    for rule in rules:
        rule.update(spec.get("set_all", {}))

    with open(RULES_PATH, "w", encoding="utf-8") as f:
        for rule in rules:
            ordered = {k: rule[k] for k in KEY_ORDER if k in rule}
            f.write(json.dumps(ordered, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"{len(spec.get('changes', {}))} regras alteradas, {len(spec.get('new', []))} novas, total {len(rules)}")


if __name__ == "__main__":
    main()
