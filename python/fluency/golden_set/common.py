"""Funções compartilhadas pelos scripts do conjunto de referência."""

import json
import re

from fluency.judge.normalize import normalize, tokens  # noqa: F401  (reexportados para os scripts do conjunto)
from fluency.paths import GOLDEN_SET

ROOT = GOLDEN_SET
ITEMS_PATH = ROOT / "items.jsonl"
TAXONOMY_PATH = ROOT / "taxonomy.json"


def load_jsonl(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            line = line.strip()
            if not line:
                continue
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError as e:
                raise SystemExit(f"{path}:{number}: JSON inválido: {e}")
    return rows


def load_items():
    return load_jsonl(ITEMS_PATH)


def load_taxonomy():
    return json.loads(TAXONOMY_PATH.read_text(encoding="utf-8"))


def find_span(text, span):
    """(início, fim) da primeira ocorrência de span em text, respeitando
    limites de palavra ("is" não casa dentro de "this"). None se não achar."""
    if not span:
        return None
    prefix = r"(?<!\w)" if span[0].isalnum() else ""
    suffix = r"(?!\w)" if span[-1].isalnum() else ""
    match = re.search(prefix + re.escape(span) + suffix, text)
    return match.span() if match else None


def apply_correction(text, span, correction):
    position = find_span(text, span)
    if position is None:
        return None
    start, end = position
    return text[:start] + correction + text[end:]


def token_range(text, span):
    """Intervalo de tokens normalizados que o span ocupa no texto."""
    text_tokens = tokens(text)
    span_tokens = tokens(span or "")
    if not span_tokens:
        return None
    size = len(span_tokens)
    for i in range(len(text_tokens) - size + 1):
        if text_tokens[i:i + size] == span_tokens:
            return (i, i + size)
    return None


def edit_distance(a, b):
    previous = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        current = [i]
        for j, y in enumerate(b, 1):
            current.append(min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (x != y)))
        previous = current
    return previous[-1]
