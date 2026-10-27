"""Valida items.jsonl contra a taxonomia e mostra estatísticas.

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.golden_set.validate
"""

import re
import sys
from collections import Counter

from fluency.golden_set.common import apply_correction, find_span, load_items, load_taxonomy, normalize

REQUIRED = {"id", "text", "theme", "accepted"}
OPTIONAL = {"context", "intended_pt", "level", "tags", "errors", "pair", "stt_risk", "variety", "notes", "disputed", "sources"}
ERROR_KEYS = {"type", "span", "corrections", "rule"}


def check_item(item, taxonomy, problems, warnings):
    item_id = item.get("id", "?")

    def problem(message):
        problems.append(f"{item_id}: {message}")

    keys = set(item)
    for missing in sorted(REQUIRED - keys):
        problem(f"campo obrigatório ausente: {missing}")
    for unknown in sorted(keys - REQUIRED - OPTIONAL):
        problem(f"campo desconhecido: {unknown}")
    if not re.fullmatch(r"GS-\d{3}", str(item_id)):
        problem("id fora do formato GS-000")
    if item.get("theme") not in taxonomy["themes"]:
        problem(f"tema desconhecido: {item.get('theme')}")
    if item.get("level", "core") not in taxonomy["levels"]:
        problem(f"nível desconhecido: {item.get('level')}")
    if item.get("variety", "both") not in taxonomy["varieties"]:
        problem(f"variedade desconhecida: {item.get('variety')}")
    for tag in item.get("tags", []):
        if tag not in taxonomy["tags"]:
            problem(f"etiqueta desconhecida: {tag}")
    if item.get("disputed") and not (item.get("notes") and item.get("sources")):
        problem("item disputado precisa de notes e sources explicando a divergência")
    for source in item.get("sources", []):
        if not str(source).startswith("http"):
            problem(f"fonte não é uma URL: {source!r}")

    text = item.get("text", "")
    accepted = {normalize(a) for a in item.get("accepted") or []}
    if not accepted:
        problem("accepted vazio")
    errors = item.get("errors", [])

    if not errors:
        if normalize(text) not in accepted:
            problem("frase correta precisa estar em accepted")
        return

    if normalize(text) in accepted:
        problem("frase com erro aparece em accepted")

    corrected = text
    for error in errors:
        for unknown in sorted(set(error) - ERROR_KEYS):
            problem(f"campo desconhecido no erro: {unknown}")
        if error.get("type") not in taxonomy["error_types"]:
            problem(f"tipo de erro desconhecido: {error.get('type')}")
        span = error.get("span", "")
        if find_span(text, span) is None:
            problem(f"span não encontrado no texto: {span!r}")
            continue
        corrections = error.get("corrections") or []
        if not corrections:
            problem(f"span {span!r} sem correções")
            continue
        if not error.get("rule"):
            problem(f"span {span!r} sem regra")
        if len(errors) == 1:
            for correction in corrections:
                result = apply_correction(text, span, correction)
                if normalize(result) not in accepted:
                    warnings.append(f"{item_id}: a correção {correction!r} gera uma frase fora de accepted: {result!r}")
        corrected = apply_correction(corrected, span, corrections[0]) or corrected

    if normalize(corrected) not in accepted:
        problem(f"aplicar as correções principais não gera uma frase aceita: {corrected!r}")


def print_stats(items):
    with_errors = [i for i in items if i.get("errors")]
    types = Counter(e["type"] for i in with_errors for e in i["errors"])
    themes = Counter(i.get("theme") for i in items)
    levels = Counter(i.get("level", "core") for i in items)
    print(f"Itens: {len(items)} (com erro: {len(with_errors)}, corretos: {len(items) - len(with_errors)})")
    print(f"Níveis: {dict(levels)}")
    print(f"Disputados (fora da pontuação principal): {sum(1 for i in items if i.get('disputed'))}")
    print(f"Para gravar (stt_risk): {sum(1 for i in items if i.get('stt_risk'))}")
    print("Erros por tipo:")
    for name, count in types.most_common():
        print(f"  {name:<14} {count}")
    print("Itens por tema:")
    for name, count in themes.most_common():
        print(f"  {name:<20} {count}")
    print()


def main():
    taxonomy = load_taxonomy()
    items = load_items()
    problems, warnings = [], []

    for item_id, count in Counter(i.get("id") for i in items).items():
        if count > 1:
            problems.append(f"{item_id}: id repetido ({count}x)")

    by_id = {i.get("id"): i for i in items}
    for item in items:
        check_item(item, taxonomy, problems, warnings)
        pair = item.get("pair")
        if not pair:
            continue
        other = by_id.get(pair)
        if other is None:
            problems.append(f"{item['id']}: pair aponta para um id inexistente ({pair})")
        elif bool(other.get("errors")) == bool(item.get("errors")):
            warnings.append(f"{item['id']}: o par {pair} tem o mesmo status (os dois com erro ou os dois corretos)")

    print_stats(items)
    for warning in warnings:
        print(f"AVISO  {warning}")
    for p in problems:
        print(f"ERRO   {p}")
    if problems:
        print(f"\n{len(problems)} erro(s).")
        sys.exit(1)
    print(f"\nOK: conjunto válido ({len(warnings)} aviso(s)).")


if __name__ == "__main__":
    main()
