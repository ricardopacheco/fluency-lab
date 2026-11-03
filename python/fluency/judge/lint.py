"""Motor de referência das regras fixas (linters), sem IA.

Uso como biblioteca: Linter().check("He work from home.")
Uso na linha de comando, da raiz do repositório: PYTHONPATH=python python3 -m fluency.judge.lint "He work from home."

Os dados ficam em data/content/linters/; o serviço de julgamento do app usa este mesmo código.
"""

import json
import re
import sys

from fluency.paths import CMUDICT, CONTENT

LINTERS_DIR = CONTENT / "linters"
VOWELS = {"AA", "AE", "AH", "AO", "AW", "AY", "EH", "ER", "EY", "IH", "IY", "OW", "OY", "UH", "UW"}
BEFORE_WINDOW = 40
NOT_AFTER_ARTICLE = {"is", "are", "was", "were", "and", "or", "of", "to", "in", "on", "at", "if", "as", "isn't", "wasn't"}


def normalize(text):
    return " ".join(text.replace("’", "'").replace("‘", "'").lower().split())


def build_lists(lexicon):
    lists = dict(lexicon["lists"])
    rows = [v.split("|") for v in lexicon["verbs"]]
    exclude = set(lexicon.get("past_only_exclude", []))
    lists["VERB_BASE"] = sorted({r[0] for r in rows})
    # Bases cujo passado é diferente (put/cut/read ficam de fora: "he put" pode ser passado).
    lists["VERB_BASE_UNAMBIG"] = sorted({r[0] for r in rows if r[2] != r[0]})
    lists["VERB_3S"] = sorted({r[1] for r in rows})
    lists["VERB_PAST"] = sorted({r[2] for r in rows if r[2] != r[0]})
    lists["VERB_PP"] = sorted({r[3] for r in rows if r[3] != r[0]})
    lists["VERB_PAST_ONLY"] = sorted({r[2] for r in rows if r[2] not in (r[0], r[3]) and r[2] not in exclude})
    return lists


def expand(pattern, lists):
    def replace(match):
        items = sorted(lists[match.group(1)], key=len, reverse=True)
        return "|".join(items)
    return re.sub(r"\{([A-Z][A-Z_0-9]*)\}", replace, pattern)


def load_cmudict(path=CMUDICT):
    """Palavra → primeiro fonema. Sem o dicionário, a regra do a/an deixaria de julgar, então o erro é alto."""
    if not path.exists():
        raise FileNotFoundError(f"CMUdict não encontrado em {path}: a regra fixa do a/an (LN-A-AN) depende dele. "
                                "O arquivo é commitado em data/cmudict/; restaure-o com o git.")
    first = {}
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.split("#")[0].split()
            if len(parts) < 2 or "(" in parts[0]:
                continue
            first.setdefault(parts[0].lower(), re.sub(r"\d", "", parts[1]))
    if not first:
        raise ValueError(f"CMUdict sem nenhuma palavra em {path}: a regra fixa do a/an (LN-A-AN) depende dele.")
    return first


class Linter:
    def __init__(self, directory=LINTERS_DIR, cmudict=CMUDICT):
        lexicon = json.loads((directory / "lexicon.json").read_text(encoding="utf-8"))
        config = json.loads((directory / "linters.json").read_text(encoding="utf-8"))
        lists = build_lists(lexicon)
        self.rules = []
        for spec in config["linters"]:
            compiled = dict(spec)
            if "pattern" in spec:
                compiled["regex"] = re.compile(expand(spec["pattern"], lists))
            compiled["unless_regex"] = [re.compile(expand(p, lists)) for p in spec.get("unless", [])]
            compiled["before_regex"] = [re.compile(expand(p, lists)) for p in spec.get("unless_before", [])]
            self.rules.append(compiled)
        # Carrega aqui, e não na primeira frase: sem o dicionário, o processo para antes de julgar.
        self.first_phone = load_cmudict(cmudict) if any(r.get("special") == "a_an" for r in self.rules) else {}

    def check(self, text):
        original = " ".join(text.replace("’", "'").replace("‘", "'").split())
        normalized = original.lower()
        findings = []
        for rule in self.rules:
            if rule.get("special") == "a_an":
                findings += self._check_a_an(rule, original, normalized)
                continue
            if any(u.search(normalized) for u in rule["unless_regex"]):
                continue
            for match in rule["regex"].finditer(normalized):
                before = normalized[max(0, match.start() - BEFORE_WINDOW):match.start()]
                if any(b.search(before) for b in rule["before_regex"]):
                    continue
                findings.append(self._finding(rule, original, match.start(), match.end()))
                break
        return findings

    def _check_a_an(self, rule, original, normalized):
        findings = []
        for match in re.finditer(r"\b(a|an)\s+([a-z][a-z'-]*)\b", normalized):
            article = original[match.start(1):match.end(1)]
            word = original[match.start(2):match.end(2)]
            if len(word) > 1 and word.isupper():
                continue  # sigla: a pronúncia depende das letras
            if article == "A" and match.start() > 0:
                continue  # "Company A", "between A and B": rótulo, não artigo
            if match.group(2) in NOT_AFTER_ARTICLE:
                continue  # "A is the first letter": não é artigo
            phone = self.first_phone.get(match.group(2).split("-")[0])
            if phone is None:
                continue
            expected = "an" if phone in VOWELS else "a"
            if match.group(1) != expected:
                findings.append(self._finding(rule, original, match.start(), match.end()))
        return findings

    @staticmethod
    def _finding(rule, original, start, end):
        return {"linter": rule["id"], "rule_id": rule["rule_id"], "type": rule["type"],
                "span": original[start:end], "start": start, "end": end}


if __name__ == "__main__":
    linter = Linter()
    for sentence in sys.argv[1:] or [line.strip() for line in sys.stdin if line.strip()]:
        hits = linter.check(sentence)
        print(sentence)
        for h in hits:
            print(f"  {h['linter']} → {h['rule_id']} ({h['type']}): {h['span']!r}")
