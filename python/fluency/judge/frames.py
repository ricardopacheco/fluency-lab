"""Moldes de resposta para perguntas pessoais, sem IA.

Sintaxe:
  (a|b)    alternativas
  [x]      trecho opcional
  {SLOT}   lacuna: um padrão (TIME, DAY, NUMBER, N2, YEAR, JOB, THING, ORG_NAME,
           PLACE_NAME) ou uma lista fechada de data/content/frames/slots.json
           (CITY, FOOD, LOC, EMPLOYER, TECH_LIST...)

Exemplo: "I [usually] (wake|get) up at {TIME}." casa com "I usually wake up at 7 a.m."
A comparação usa o mesmo normalizador do conjunto de referência (minúsculas,
sem pontuação, contrações sem ambiguidade expandidas).

judge() dá os três resultados (docs/03, respostas pessoais): as regras fixas
rodam antes dos moldes.

Frames guarda as lacunas e o cache de uma pasta de dados, para cada pacote carregado ter os seus. As
funções soltas (matches, judge...) usam o Frames de data/ ou de FLUENCY_DATA, lido no primeiro uso.
"""

import json
import re
from functools import lru_cache

from fluency.judge.normalize import normalize
from fluency.paths import CONTENT

SLOTS_FILE = CONTENT / "frames" / "slots.json"
NUMBER_WORDS = ("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen "
                "seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred").split()
DAYS = "monday tuesday wednesday thursday friday saturday sunday".split()
_NUMBER = r"(?:\d+|(?:%s)(?:[ -](?:%s))?)" % ("|".join(NUMBER_WORDS), "|".join(NUMBER_WORDS))
# Palavras que encerram um nome próprio no molde (I work at Nubank in Campinas).
_ORG_END = r"(?: (?:since|for|ago|in|at|on|is|am|are)\b|$)"
_PLACE_END = r"(?: (?:since|for|ago|in|at|on|with|and|to|from|of|the|a|an|is|are|was|were|now|too|also|very|really|near|close|as|not)\b|$)"
PATTERNS = {
    "TIME": r"(?:%s(?: \d{2}| (?:oh )?(?:five|ten|fifteen|twenty|twenty five|thirty|thirty five|forty|forty five|fifty|fifty five))?(?: o'clock)?(?: ?(?:am|pm|in the morning|in the afternoon|in the evening|at night))?|noon|midnight|half past %s|(?:a )?quarter (?:past|to|after|of) %s)" % (_NUMBER, _NUMBER, _NUMBER),
    "DAY": r"(?:%s)s?" % "|".join(DAYS),
    "NUMBER": _NUMBER,
    "N2": r"(?:[2-9]|[1-9]\d|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty|fifty|sixty|ninety)",
    "YEAR": r"(?:19\d\d|20\d\d)",
    "JOB": r"(?:(?!(?:i|he|she|we|they|you|it|my|the|a|an|is|am|are|yes|no)\b)(?!\d)\w+(?: (?!(?:is|am|are|at|in|on|for|since|ago|and)\b)\w+){0,2})",
    "THING": r"(?:(?!(?:since|ago|to)\b)\w+(?: (?!(?:since|ago)\b)\w+){0,9})",
    # Nome de empresa: recusa artigo na frente e substantivo comum sem artigo (I work at bank, at police).
    "ORG_NAME": r"(?:(?!(?:{WORKPLACE}|{INSTITUTION})%s)(?!(?:the|a|an|home|my|i|he|she|we|they|you|it)\b)\w+(?: (?!(?:since|for|ago|in|at|on|is|am|are)\b)\w+){0,3})" % _ORG_END,
    # Nome de lugar: recusa artigo na frente, lugar que pede "the" (lives in USA, in countryside)
    # e palavra comum sozinha (lives in home, in downtown).
    "PLACE_NAME": r"(?:(?!(?:{THE_PLACE}|{NO_PLACE})%s)(?!(?:the|a|an|my|his|her|our|your|their)\b)\w+(?: (?!(?:since|for|ago|in|at|on|with|and|to|from|of|the|a|an|is|are|was|were|now|too|also|very|really|near|close)\b)\w+){0,3})" % _PLACE_END,
}


# Lacunas que aceitam texto livre. Resposta aceita só por causa delas também vai para a revisão diária
# (decisão do usuário, docs/03): é por elas que passam as erradas da bateria cega.
OPEN_PATTERNS = ("JOB", "THING", "ORG_NAME", "PLACE_NAME")


def load_slots(path=SLOTS_FILE, closed=False):
    """Padrões + listas fechadas, com as referências {NOME} já resolvidas.
    closed=True troca as lacunas abertas por um padrão que nunca casa."""
    lists = json.loads(path.read_text(encoding="utf-8"))["slots"]
    raw = dict(PATTERNS, **{name: "(?:%s)" % "|".join(items) for name, items in lists.items()})
    if closed:
        raw.update({name: r"(?!x)x" for name in OPEN_PATTERNS})
    resolved = {}

    def resolve(name, stack=()):
        if name in stack:
            raise SystemExit(f"lacuna circular: {' → '.join(stack + (name,))}")
        if name not in resolved:
            resolved[name] = re.sub(r"\{([A-Z][A-Z0-9_]*)\}", lambda m: resolve(m.group(1), stack + (name,)), raw[name])
        return resolved[name]

    for name in raw:
        resolve(name)
    return resolved


def _translate(frame, slots):
    """Cada palavra ou lacuna vira ' ' + átomo; a resposta normalizada é
    comparada com um espaço na frente. Assim um trecho opcional leva o próprio
    espaço junto: 'I [usually] wake' → ' i(?: usually)? wake'."""
    out, i = [], 0
    while i < len(frame):
        ch = frame[i]
        if ch == "{":
            end = frame.index("}", i)
            out.append(" " + slots[frame[i + 1:end]])
            i = end + 1
        elif ch in "[(":
            out.append("(?:")
            i += 1
        elif ch == "]":
            out.append(")?")
            i += 1
        elif ch in "|)":
            out.append(ch)
            i += 1
        else:
            j = i
            while j < len(frame) and frame[j] not in "{[]()|":
                j += 1
            out += [" " + re.escape(token) for token in normalize(frame[i:j]).split()]
            i = j
    return "^" + "".join(out) + "$"


class Frames:
    """Os moldes sobre as lacunas de um slots.json, com o próprio cache."""

    def __init__(self, slots_file):
        self.slots = load_slots(slots_file)
        self.closed_slots = load_slots(slots_file, closed=True)
        self._compiled = {}

    def compile(self, frame, closed=False):
        key = (frame, closed)
        if key not in self._compiled:
            self._compiled[key] = re.compile(_translate(frame, self.closed_slots if closed else self.slots))
        return self._compiled[key]

    def matches(self, frame, answer, closed=False):
        return bool(self.compile(frame, closed).match(" " + normalize(answer)))

    def via_open_slot(self, frames, answer):
        """A resposta só é aceita com uma lacuna aberta (profissão, tarefa, empresa, lugar):
        o app diz "certo", e a tentativa também vai para a revisão diária."""
        return any(self.matches(f, answer) for f in frames) and not any(self.matches(f, answer, closed=True) for f in frames)

    def judge(self, frames, answer, linter, linters_off=()):
        """(resultado, achados das regras fixas, conflito). Resultado: "certo",
        "errado" (uma regra fixa disparou) ou "nao_reconhecido" (nenhum molde
        aceitou e nenhuma regra disparou). Conflito: a regra disparou e um molde
        também aceitou; a tentativa vai para a revisão, para achar falso positivo.
        linters_off: regras fixas que não valem no item (I have 8 years, de experiência)."""
        hits = [h for h in linter.check(answer) if h["linter"] not in linters_off]
        accepted = any(self.matches(f, answer) for f in frames)
        if hits:
            return "errado", hits, accepted
        return ("certo" if accepted else "nao_reconhecido"), [], False


@lru_cache(maxsize=1)
def default_frames():
    return Frames(SLOTS_FILE)


def compile_frame(frame, closed=False):
    return default_frames().compile(frame, closed)


def matches(frame, answer, closed=False):
    return default_frames().matches(frame, answer, closed)


def via_open_slot(frames, answer):
    return default_frames().via_open_slot(frames, answer)


def judge(frames, answer, linter, linters_off=()):
    return default_frames().judge(frames, answer, linter, linters_off)


def __getattr__(name):
    # Lidos só se alguém pedir: o serviço carrega o próprio pacote, e no Docker data/ não existe.
    if name == "SLOTS":
        return default_frames().slots
    if name == "CLOSED_SLOTS":
        return default_frames().closed_slots
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


if __name__ == "__main__":
    tests = [
        ("I [usually] (wake|get) up at {TIME}.", "I usually wake up at 7 a.m.", True),
        ("I [usually] (wake|get) up at {TIME}.", "I get up at seven.", True),
        ("I [usually] (wake|get) up at {TIME}.", "I wakes up at seven.", False),
        ("I'm {NUMBER} [years old].", "I am 42 years old.", True),
        ("I'm {NUMBER} [years old].", "I have 42 years.", False),
        ("I'm (a|an) {JOB}.", "I'm a backend developer.", True),
        ("I'm (a|an) {JOB}.", "I'm developer.", False),
        ("(Yes, I (like it|do)|No, I don't).", "Yes, I like it.", True),
        ("(Yes, I (like it|do)|No, I don't).", "Yes, I like.", False),
        ("I usually have {FOOD}.", "I usually have two slices of toast.", True),
        ("I usually have {FOOD}.", "I usually have a bread.", False),
        ("I live with {PEOPLE}.", "I live with two friend.", False),
        ("I work at {ORG_NAME}.", "I work at Nubank.", True),
        ("I work at {ORG_NAME}.", "I work at bank.", False),
        ("He lives in {PLACE_NAME}.", "He lives in Campinas.", True),
        ("He lives in {PLACE_NAME}.", "He lives in USA.", False),
        ("He lives in {PLACE_NAME}.", "He lives in home.", False),
        ("I work {EMPLOYER}.", "I work at the army.", False),
        ("I work {EMPLOYER}.", "I work in the army.", True),
    ]
    failed = [(f, a) for f, a, ok in tests if matches(f, a) != ok]
    print("OK" if not failed else f"FALHAS: {failed}")
