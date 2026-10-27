"""Funções compartilhadas pelos scripts do conjunto de referência."""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ITEMS_PATH = ROOT / "items.jsonl"
TAXONOMY_PATH = ROOT / "taxonomy.json"

# Só contrações sem ambiguidade. 's (is/has) e 'd (would/had) ficam como estão,
# por isso as listas de "accepted" trazem as duas formas quando preciso.
_CONTRACTIONS = [
    (r"\bcan't\b", "can not"),
    (r"\bcannot\b", "can not"),
    (r"\bwon't\b", "will not"),
    (r"\bshan't\b", "shall not"),
    (r"n't\b", " not"),
    (r"'m\b", " am"),
    (r"'re\b", " are"),
    (r"'ve\b", " have"),
    (r"'ll\b", " will"),
    (r"'s been\b", " has been"),
    (r"\b(it|that|there|what|where|here|how)'s\b", r"\1 is"),
]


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


def normalize(text):
    """Forma canônica para comparar frases faladas: ignora maiúsculas,
    pontuação e contrações sem ambiguidade (I'm = I am). OK e okay viram
    a mesma forma, assim como % e percent."""
    t = text.lower().replace("’", "'").replace("‘", "'").replace("%", " percent")
    for pattern, repl in _CONTRACTIONS:
        t = re.sub(pattern, repl, t)
    t = t.replace(".", "")
    t = re.sub(r"[^\w\s']", " ", t)
    t = re.sub(r"\bok\b", "okay", t)  # depois de tirar os pontos, para pegar também "o.k."
    return " ".join(t.split())


def tokens(text):
    return normalize(text).split()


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
