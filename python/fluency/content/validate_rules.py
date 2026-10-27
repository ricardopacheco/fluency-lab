"""Valida a biblioteca de regras e gera data/content/rules/REVIEW.md.

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.content.validate_rules
"""

import json
import sys
from collections import Counter

from fluency.paths import CONTENT

ROOT = CONTENT
RULES_PATH = ROOT / "rules" / "rules.jsonl"
REVIEW_PATH = ROOT / "rules" / "REVIEW.md"

REQUIRED = {"id", "category", "title", "cefr", "rule_en", "rule_pt", "reminder", "examples", "wrong", "status"}
OPTIONAL = {"week", "sources", "notes"}
PREFIX = {"grammar": "R-", "variety": "R-", "lexical": ("L-", "R-"), "pronunciation": "P-"}
CEFR = {"A1", "A2", "B1", "B2", "C1", "C2"}
STATUS = {"draft", "reviewed"}


def load():
    rules = []
    for number, line in enumerate(RULES_PATH.read_text(encoding="utf-8").splitlines(), 1):
        if line.strip():
            try:
                rules.append(json.loads(line))
            except json.JSONDecodeError as e:
                sys.exit(f"{RULES_PATH}:{number}: JSON inválido: {e}")
    return rules


def check(rule, problems):
    rid = rule.get("id", "?")
    keys = set(rule)
    for missing in sorted(REQUIRED - keys):
        problems.append(f"{rid}: campo obrigatório ausente: {missing}")
    for unknown in sorted(keys - REQUIRED - OPTIONAL):
        problems.append(f"{rid}: campo desconhecido: {unknown}")
    category = rule.get("category")
    if category not in PREFIX:
        problems.append(f"{rid}: categoria desconhecida: {category}")
    elif not rid.startswith(PREFIX[category]):
        problems.append(f"{rid}: prefixo do id não combina com a categoria {category}")
    if rule.get("cefr") not in CEFR:
        problems.append(f"{rid}: nível CEFR inválido: {rule.get('cefr')}")
    if rule.get("status") not in STATUS:
        problems.append(f"{rid}: status inválido: {rule.get('status')}")
    if "week" in rule and not isinstance(rule["week"], int):
        problems.append(f"{rid}: week precisa ser inteiro")
    if not rule.get("examples"):
        problems.append(f"{rid}: sem exemplos")
    for pair in rule.get("wrong", []):
        if pair.get("wrong") == pair.get("right") or not pair.get("right"):
            problems.append(f"{rid}: par errado/certo inválido: {pair}")
    if rule.get("status") == "reviewed" and not rule.get("sources"):
        problems.append(f"{rid}: regra revisada precisa de sources")


def cell(text):
    return str(text).replace("|", "\\|")


def render(rules):
    lines = ["# Biblioteca de regras: revisão", "", "Gerado por `python/fluency/content/validate_rules.py`. Não edite à mão.", ""]
    for category in ("grammar", "variety", "lexical", "pronunciation"):
        group = [r for r in rules if r["category"] == category]
        if not group:
            continue
        lines += [f"## {category} ({len(group)})", "",
                  "| ID | CEFR | Sem. | Regra (EN) | Regra (PT) | Lembrete | Status |", "|---|---|---|---|---|---|---|"]
        for r in group:
            lines.append(f"| {r['id']} | {r['cefr']} | {r.get('week', '')} | {cell(r['rule_en'])} | {cell(r['rule_pt'])} "
                         f"| {cell(r['reminder'])} | {r['status']} |")
        lines.append("")
    return "\n".join(lines)


def main():
    rules = load()
    problems = []
    for rid, count in Counter(r.get("id") for r in rules).items():
        if count > 1:
            problems.append(f"{rid}: id repetido ({count}x)")
    for rule in rules:
        check(rule, problems)
    print(f"Regras: {len(rules)} | por categoria: {dict(Counter(r.get('category') for r in rules))}")
    print(f"Por status: {dict(Counter(r.get('status') for r in rules))}")
    for p in problems:
        print(f"ERRO   {p}")
    if problems:
        sys.exit(1)
    REVIEW_PATH.write_text(render(rules), encoding="utf-8")
    print(f"OK. Revisão gerada em {REVIEW_PATH.relative_to(ROOT.parent.parent)}")


if __name__ == "__main__":
    main()
