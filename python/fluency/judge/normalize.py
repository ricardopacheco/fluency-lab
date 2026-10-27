"""Normalizador das respostas faladas, usado pelos moldes, pelo conjunto de referência e pelo serviço de julgamento."""

import re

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
