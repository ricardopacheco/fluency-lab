"""Valida as fichas de contrações (data/content/contractions/contractions.json) e gera
data/content/contractions/REVIEW.md.

Confere: campos obrigatórios, grupo e registro, IPA bem formado, aproximação
dentro da chave de leitura, exemplos com a contração e sem regra fixa
disparando, formas certas dos erros típicos sem regra fixa. O IPA americano é
comparado com o ipa_dict local; diferença vira nota, não erro (o ipa_dict tem
variantes e algumas formas raras).

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.content.validate_contractions
"""

import json
import re

from fluency.judge.lint import Linter
from fluency.paths import CONTENT, DOWNLOADS, ROOT

FILE = CONTENT / "contractions" / "contractions.json"
REVIEW = CONTENT / "contractions" / "REVIEW.md"
IPA_US = DOWNLOADS / "tier1" / "ipa_dict" / "en_US.txt"
RULES = CONTENT / "rules" / "rules.jsonl"
GROUPS = {"be": "be", "have": "have", "will": "will", "would_had": "would / had", "negative": "Negativas",
          "modal_have": "Modal + have", "let": "let's", "reduction": "Reduções informais"}
REGISTERS = {"standard": "", "informal": " *(informal)*", "nonstandard": " *(fora do padrão)*"}
STATUSES = {"draft", "reviewed"}
REQUIRED = ["contraction", "group", "register", "full", "ipa_us", "ipa_uk", "sounds_like", "warnings_en", "warnings_pt",
            "examples", "status"]
# Com REQUIRED, os campos que a carga do app aceita numa ficha; ela recusa os outros, e o make_pack também.
OPTIONAL = ["written", "sounds_like_uk", "wrong", "rule_ids", "audio"]
# A chave de leitura usa só letras do português, com os acentos da chave, e começa com maiúscula.
APPROX = re.compile(r"^[A-ZÁÉÊÍÓÔÚÂ][a-záéêíóôúâ]*$")


def load_ipa_dict():
    entries = {}
    for line in IPA_US.read_text(encoding="utf-8").splitlines():
        word, _, ipa = line.partition("\t")
        entries[word] = [x.strip() for x in ipa.split(",")]
    return entries


def comparable(ipa):
    """IPA no estilo dos dicionários × ipa_dict: sem acento, duração e símbolos estreitos."""
    t = ipa.strip("/")
    for a, b in (("ˈ", ""), ("ˌ", ""), ("ː", ""), (".", ""), ("ɹ", "r"), ("ɫ", "l"), ("ɝ", "ɜr"), ("ɚ", "ər"),
                 ("ɡ", "g"), ("ɑ", "a"), ("ʌ", "ə"), ("ɛ", "e")):
        t = t.replace(a, b)
    return t


def check(data, linter, ipa_dict, rule_ids):
    problems, notes, seen = [], [], set()
    for item in data["items"]:
        c = item.get("contraction", "?")
        problems += [f"{c}: falta {f}" for f in REQUIRED if not item.get(f)]
        problems += [f"{c}: campo desconhecido {f}" for f in sorted(item.keys() - {*REQUIRED, *OPTIONAL})]
        problems += [f"{c}: regra inexistente {r}" for r in item.get("rule_ids", []) if r not in rule_ids]
        if c in seen:
            problems.append(f"{c}: repetida")
        seen.add(c)
        if item.get("group") not in GROUPS:
            problems.append(f"{c}: grupo desconhecido {item.get('group')!r}")
        if item.get("register") not in REGISTERS:
            problems.append(f"{c}: registro desconhecido {item.get('register')!r}")
        if item.get("status") not in STATUSES:
            problems.append(f"{c}: status desconhecido {item.get('status')!r}")
        if len(item.get("warnings_en", [])) != len(item.get("warnings_pt", [])):
            problems.append(f"{c}: avisos em inglês e em português em número diferente")
        for ipa in item.get("ipa_us", []) + item.get("ipa_uk", []):
            if not re.fullmatch(r"/[^/\s]+/", ipa):
                problems.append(f"{c}: IPA mal formado {ipa!r}")
        for key in ("sounds_like", "sounds_like_uk"):
            if key in item and not APPROX.match(item[key]):
                problems.append(f"{c}: aproximação fora da chave {item[key]!r}")
        reference = ipa_dict.get(c.lower())
        if reference is None:
            notes.append(f"{c}: sem referência no ipa_dict")
        elif not {comparable(x) for x in item["ipa_us"]} & {comparable(x) for x in reference}:
            notes.append(f"{c}: IPA EUA {item['ipa_us']} × ipa_dict {reference}")
        for example in item.get("examples", []):
            if item.get("written", True) and c.lower() not in example.lower().replace("’", "'"):
                problems.append(f"{c}: exemplo sem a contração: {example!r}")
            hits = [h["linter"] for h in linter.check(example)]
            if hits and item.get("register") == "standard":
                problems.append(f"{c}: regra fixa {hits} no exemplo {example!r}")
            elif hits:
                notes.append(f"{c}: regra fixa {hits} no exemplo informal {example!r}")
        for pair in item.get("wrong", []):
            hits = [h["linter"] for h in linter.check(pair["right"])]
            if hits:
                problems.append(f"{c}: regra fixa {hits} na forma certa {pair['right']!r}")
    return problems, notes


def render_review(data):
    lines = ["# Contrações e reduções: revisão", "", "Gerado por `python/fluency/content/validate_contractions.py`. Não edite à mão.",
             "", "## Chave de leitura das aproximações", ""]
    lines += [f"- {k}" for k in data["key_pt"]]
    group = None
    for item in data["items"]:
        if item["group"] != group:
            group = item["group"]
            lines += ["", f"## {GROUPS[group]}", "",
                      "| Contração | Forma cheia | IPA EUA · RU | Soa como | Avisos | Exemplos | Erro típico | Status |",
                      "|---|---|---|---|---|---|---|---|"]
        sounds = item["sounds_like"] + (f" (RU: {item['sounds_like_uk']})" if item.get("sounds_like_uk") else "")
        wrong = " · ".join(f"~~{w['wrong']}~~ → {w['right']}" for w in item.get("wrong", []))
        lines.append(f"| *{item['contraction']}*{REGISTERS[item['register']]} | {' · '.join(item['full'])} | "
                     f"{', '.join(item['ipa_us'])} · {', '.join(item['ipa_uk'])} | {sounds} | {' '.join(item['warnings_pt'])} | "
                     f"{' · '.join(item['examples'])} | {wrong} | {item['status']} |")
    return "\n".join(lines) + "\n"


def main():
    data = json.loads(FILE.read_text(encoding="utf-8"))
    rule_ids = {json.loads(l)["id"] for l in RULES.read_text(encoding="utf-8").splitlines() if l.strip()}
    problems, notes = check(data, Linter(), load_ipa_dict(), rule_ids)
    by_status = {}
    for item in data["items"]:
        by_status[item["status"]] = by_status.get(item["status"], 0) + 1
    print(f"Fichas: {len(data['items'])} | por status: {by_status}")
    for note in notes:
        print(f"  nota: {note}")
    for problem in problems:
        print(f"  PROBLEMA: {problem}")
    if problems:
        raise SystemExit(f"{len(problems)} problemas; REVIEW.md não foi gerado")
    REVIEW.write_text(render_review(data), encoding="utf-8")
    print(f"OK. Revisão gerada em {REVIEW.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
