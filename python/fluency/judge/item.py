"""O julgamento de um item do pacote, nos 4 tipos (docs/03, "Comparação das respostas" e "Respostas pessoais").

judge_item() é a função única do serviço e do retrato:
  1. tira as hesitações; o que sobra vazio é não reconhecido, em todos os tipos;
  2. roda as regras fixas, que vêm antes da lista e dos moldes;
  3. compara com os moldes (frame) ou com accepted, pelo normalizador.
"""

import re

from fluency.judge.frames import default_frames
from fluency.judge.normalize import tokens

TYPES = ("cue_pt", "transform", "frame", "chunk")
ELLIPSIS = "..."
CONFLICT = "conflito"
OPEN_SLOT = "lacuna_aberta"
ELLIPSIS_ONLY = "reticencias"
NOT_RECOGNIZED = "nao_reconhecido"

# A vírgula em volta sai junto: "He, um, work" precisa virar "He work" para a regra fixa ver. Fim de frase
# fica: "Where you work, um?" continua pergunta. umbrella, mum, uh-huh e um-hum não são hesitação.
_HESITATION = re.compile(
    r"(?:,\s*)?(?<![\w'’-])(?:uh|um)(?![\w'’]|-\w)(?:\s*(?:[,;:…—–]|\.+(?=\s+\S)|-+(?=\s|$)))*", re.IGNORECASE)


def strip_hesitations(text):
    """A resposta sem uh e um (docs/03, "Autocorreção e lembretes breves"). Sem hesitação, volta idêntica."""
    cleaned, removed = _HESITATION.subn(" ", text)
    if not removed:
        return text
    return re.sub(r"\s+([.?!])", r"\1", " ".join(cleaned.split()))


def _find(words, part, start, end):
    """Onde part aparece em words[start:end], ou -1."""
    for i in range(start, end - len(part) + 1):
        if words[i:i + len(part)] == part:
            return i
    return -1


def _matches_ellipsis(form, words):
    """As palavras fixas da forma, na ordem, com qualquer continuação (inclusive vazia) no lugar de cada `...`."""
    first, *middle, last = [tokens(part) for part in form.split(ELLIPSIS)]
    if len(words) < len(first) + len(last) or words[:len(first)] != first:
        return False
    end = len(words) - len(last)
    if words[end:] != last:
        return False
    position = len(first)
    for part in middle:
        found = _find(words, part, position, end)
        if found < 0:
            return False
        position = found + len(part)
    return True


def accepted_by(forms, answer):
    """"literal" se uma forma aceita a resposta sem contar as reticências, "ellipsis" se só as reticências
    aceitam, None se nenhuma aceita."""
    words = tokens(answer)
    if any(ELLIPSIS not in form and tokens(form) == words for form in forms):
        return "literal"
    if any(ELLIPSIS in form and _matches_ellipsis(form, words) for form in forms):
        return "ellipsis"
    return None


def _judge_frame(item, answer, linter, frames):
    result, hits, conflict = frames.judge(item["frames"], answer, linter, item.get("linters_off", ()))
    open_slot = result == "certo" and frames.via_open_slot(item["frames"], answer)
    return result, hits, conflict, [OPEN_SLOT] if open_slot else []


def _judge_list(item, answer, linter):
    off = item.get("linters_off", ())
    hits = [h for h in linter.check(answer) if h["linter"] not in off]
    accepted = accepted_by(item["accepted"], answer)
    if hits:
        return "errado", hits, accepted is not None, []
    if accepted:
        return "certo", [], False, [ELLIPSIS_ONLY] if accepted == "ellipsis" else []
    # Fora da lista: a transformação pede uma forma específica; PT → EN e frase-ponte admitem outras certas.
    return ("errado" if item["type"] == "transform" else NOT_RECOGNIZED), [], False, []


def judge_item(item, answer, linter, frames=None):
    """{"result", "hits", "conflict", "review"} de uma resposta a um item.

    result: "certo", "errado" ou "nao_reconhecido". hits: os achados das regras fixas, com start e end na
    resposta sem hesitações. conflict: a regra disparou e a lista ou o molde também aceitou. review: os
    motivos para a tentativa ir à revisão diária. frames: os moldes do pacote (padrão: os de data/)."""
    if item["type"] not in TYPES:
        raise ValueError(f"{item['id']}: tipo desconhecido {item['type']!r}")
    answer = strip_hesitations(answer)
    if not re.search(r"\w", answer):
        return {"result": NOT_RECOGNIZED, "hits": [], "conflict": False, "review": [NOT_RECOGNIZED]}
    if item["type"] == "frame":
        result, hits, conflict, review = _judge_frame(item, answer, linter, frames or default_frames())
    else:
        result, hits, conflict, review = _judge_list(item, answer, linter)
    if conflict:
        review = [CONFLICT]
    elif result == NOT_RECOGNIZED:
        review = [NOT_RECOGNIZED]
    return {"result": result, "hits": hits, "conflict": conflict, "review": review}
