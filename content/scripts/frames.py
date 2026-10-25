"""Moldes de resposta para perguntas pessoais, sem IA.

Sintaxe:
  (a|b)    alternativas
  [x]      trecho opcional
  {SLOT}   lacuna de um tipo (TIME, DAY, NUMBER, JOB, PLACE, ORG, THING, ADJ, NAME)

Exemplo: "I [usually] (wake|get) up at {TIME}." casa com "I usually wake up at 7 a.m."
A comparação usa o mesmo normalizador do conjunto de referência (minúsculas,
sem pontuação, contrações sem ambiguidade expandidas).
"""

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent / "golden-set" / "scripts"))
from gs_common import normalize  # noqa: E402

NUMBER_WORDS = ("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen "
                "seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred").split()
DAYS = "monday tuesday wednesday thursday friday saturday sunday".split()
_NUMBER = r"(?:\d+|(?:%s)(?:[ -](?:%s))?)" % ("|".join(NUMBER_WORDS), "|".join(NUMBER_WORDS))
SLOTS = {
    "TIME": r"(?:%s(?: \d{2})?(?: ?(?:am|pm|in the morning|in the afternoon|in the evening|at night))?|%s o'clock|noon|midnight|half past %s|quarter (?:past|to) %s)" % (_NUMBER, _NUMBER, _NUMBER, _NUMBER),
    "DAY": r"(?:%s)s?" % "|".join(DAYS),
    "NUMBER": _NUMBER,
    "JOB": r"(?:\w+(?: \w+){0,2})",
    "PLACE": r"(?:\w+(?: \w+){0,3})",
    "ORG": r"(?:\w+(?: \w+){0,3})",
    "THING": r"(?:\w+(?: \w+){0,5})",
    "ADJ": r"(?:\w+)",
    "NAME": r"(?:\w+(?: \w+)?)",
}


def _translate(frame):
    """Cada palavra ou lacuna vira ' ' + átomo; a resposta normalizada é
    comparada com um espaço na frente. Assim um trecho opcional leva o próprio
    espaço junto: 'I [usually] wake' → ' i(?: usually)? wake'."""
    out, i = [], 0
    while i < len(frame):
        ch = frame[i]
        if ch == "{":
            end = frame.index("}", i)
            out.append(" " + SLOTS[frame[i + 1:end]])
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


def compile_frame(frame):
    return re.compile(_translate(frame))


def matches(frame, answer):
    return bool(compile_frame(frame).match(" " + normalize(answer)))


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
    ]
    failed = [(f, a) for f, a, ok in tests if matches(f, a) != ok]
    print("OK" if not failed else f"FALHAS: {failed}")
