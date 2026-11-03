"""Monta a lição 1 (semana 1 na linha do tempo): 100 itens, 25 de cada tipo.

- cue_pt: frases reais em português (ManyThings/Tatoeba), por tema; todas as
  traduções em inglês viram respostas aceitas.
- transform: frases-base reais escolhidas a dedo, transformadas por regra
  determinística conforme o plano de passos de cada base.
- frame e chunk: itens escritos à mão (handwritten.json), marcados ai_generated.

Os IDs não saem da ordem do build: cada item tem o seu em handwritten.json (cue_pt_keep,
transform.bases[].steps, frames e chunks), e check_ids() guarda as regras 3 e 4 da carga (docs/03).

Uso, da raiz do repositório: PYTHONPATH=python python3 -m fluency.content.build_week01
"""

import csv
import itertools
import json
import random
import re
import zipfile
from collections import Counter, defaultdict

from fluency.judge.frames import compile_frame, matches, normalize
from fluency.judge.lint import Linter
from fluency.paths import CONTENT, DOWNLOADS, ROOT

DATA = DOWNLOADS / "tier1"
PACK = CONTENT / "packs" / "week-01"
RULES = CONTENT / "rules" / "rules.jsonl"
LEXICON = CONTENT / "linters" / "lexicon.json"
SEED = 20261025
ID_FORMAT = re.compile(r"W01-\d{3}")
PROJECT_LICENSE = "project-authored"   # texto próprio do projeto, sem licença de terceiros (data/README.md)
# Os campos que a carga do app aceita em cada tipo de item (data/README.md, "Campos de cada tipo"); ela recusa os
# outros, e o make_pack também. Um campo novo entra primeiro no app, depois aqui.
ITEM_COMMON_FIELDS = frozenset({"id", "type", "status", "theme", "rule_ids", "cefr", "prompt", "source", "ai_generated",
                                "registers", "notes"})
ITEM_FIELDS = {
    "cue_pt": ITEM_COMMON_FIELDS | {"accepted"},
    "transform": ITEM_COMMON_FIELDS | {"accepted"},
    "chunk": ITEM_COMMON_FIELDS | {"accepted"},
    "frame": ITEM_COMMON_FIELDS | {"frames", "model_answer", "structure", "examples", "linters_off"},
}
LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"]
CUE_QUOTA = {"routine_home": 7, "work_interview": 6, "people_family": 6, "food_weather_leisure": 6}
STRETCH_SHARE = 0.2   # regra 80/20 do usuário
# O "nível atual" é o nível de fala medido pelo app, que começa no básico (decisão do usuário, docs/07 item 38).
BASE_LEVELS = ("A1", "A2")
STRETCH_LEVEL = "B1"
MAX_NAME_SHARE = 0.3

# Português de Portugal e formas com "tu": o usuário fala com "você".
PT_PT = re.compile(r"\b(?:estou|está|estás|estamos|estão|estava|andas?|ando)\s+a\s+\w+r\b|\b(?:autocarro|comboio|pequeno-almoço|telemóvel|rapariga|casa de banho|frigorífico|ecrã|equipa|facto|vós|tu|estás|tens|és|vais|queres|podes|sabes|gostas|fazes|vens|consegues|precisas)\b", re.I)
NAMES = re.compile(r"\b(?:Tom|Mary|John|Ken|Mike|Jane|Bob|Jim|Tony|Bill|Lucy)\b")
ED_OK = {"interested", "tired", "bored", "married", "retired", "excited", "worried", "scared", "surprised", "need", "red", "bed", "speed", "feed", "seed", "indeed", "reed", "shed", "wed"}
# Passado igual à base: "I read a book" pode ser passado. Só entra com o presente garantido.
AMBIGUOUS_PAST = {"read", "put", "cut", "let", "set", "hit", "cost", "quit", "hurt", "shut", "spread", "beat"}
JOBS = "doctor|teacher|nurse|student|engineer|lawyer|writer|programmer|developer|designer|cook|singer|actor|actress|pilot|farmer|journalist|photographer|musician|dentist|scientist|manager|waiter|waitress"
NUM = r"(?:\d+|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?:[- ](?:one|two|three|four|five|six|seven|eight|nine))?"
# Valor típico de cada lacuna da estrutura: preenchida, a estrutura precisa casar com um molde.
STRUCTURE_FILL = {"job": "backend developer", "company": "Nubank", "kind of company": "software company",
                  "how often": "three days a week", "time": "seven", "age": "38", "city": "Campinas",
                  "country": "Brazil", "number": "eight", "a task": "a new feature",
                  "verb + -ing": "fixing", "something": "a bug", "food": "coffee", "activity": "play soccer",
                  "language": "English", "how well": "very well", "people": "my wife", "role": "CTO",
                  "technology": "Elixir", "reason": "I can focus better", "when": "next week", "day": "Friday"}

THEMES = [
    ("work_interview", r"\b(?:work|works|job|jobs|office|boss|company|meeting|computer|email|project|team|client|salary|interview|career|colleague|colleagues)\b"),
    ("people_family", r"\b(?:mother|father|brother|sister|wife|husband|son|daughter|family|parents|kids|children|mom|dad|friend|friends|people|baby|grandmother|grandfather|cousin|uncle|aunt|neighbor|neighbors)\b"),
    ("food_weather_leisure", r"\b(?:eat|eats|food|coffee|tea|lunch|dinner|hungry|thirsty|drink|drinks|cook|cooks|pizza|bread|fruit|meat|milk|rain|raining|snow|snowing|cold|hot|sunny|weather|windy|cloudy|music|movie|movies|book|books|play|plays|soccer|game|games|tv|sport|sports|guitar|piano|swim|dance|travel)\b"),
    ("routine_home", r"\b(?:home|house|room|apartment|kitchen|bed|sleep|sleeps|wake|wakes|get up|gets up|breakfast|shower|clean|cleans|morning|night|every day|usually|always)\b"),
]


def load_rules():
    return {json.loads(l)["id"] for l in RULES.read_text(encoding="utf-8").splitlines() if l.strip()}


def load_verbs():
    lexicon = json.loads(LEXICON.read_text(encoding="utf-8"))
    rows = [v.split("|") for v in lexicon["verbs"]]
    third = {r[0]: r[1] for r in rows}
    to_base = {}
    for r in rows:
        for form in r:
            to_base.setdefault(form, r[0])
    # "is", "was" e "does" não exercitam o -s de verbo lexical; "has" exercita.
    third_forms = sorted({r[1] for r in rows} - {"is", "was", "does"}, key=len, reverse=True)
    past_forms = sorted({f for r in rows for f in (r[2], r[3]) if f != r[0] and f not in ("is",)}, key=len, reverse=True)
    return third, to_base, third_forms, past_forms


def other_tense_regex(past_forms):
    words = "|".join(re.escape(f) for f in past_forms)
    return re.compile(r"\b(?:was|were|did|didn't|had|hadn't|will|won't|would|could|should|might|must|shall|been|gonna|going\s+to|used\s+to|ago|yesterday|last|%s)\b|'(?:ve|ll|d)\b" % words, re.I)


def load_levels():
    levels = {}

    def add(word, level):
        word = word.strip().lower()
        if word and (word not in levels or LEVELS.index(level) < LEVELS.index(levels[word])):
            levels[word] = level

    for name in ("cefrj-vocabulary-profile-1.5.csv", "octanove-vocabulary-profile-c1c2-1.0.csv"):
        with open(DATA / "octanove_c1c2" / name, encoding="utf-8") as f:
            for row in csv.DictReader(f):
                if row.get("CEFR") in LEVELS:
                    for headword in row["headword"].split("/"):
                        add(headword, row["CEFR"])
    for word in ("i", "you", "he", "she", "it", "we", "they", "am", "is", "are", "not", "do", "does", "a", "an", "the"):
        add(word, "A1")
    return levels


def word_level(token, levels, to_base):
    w = token.lower()
    candidates = [w, to_base.get(w, w)]
    if w.endswith("ies"):
        candidates.append(w[:-3] + "y")
    if w.endswith("es"):
        candidates.append(w[:-2])
    if w.endswith("s"):
        candidates.append(w[:-1])
    if w.endswith("ing"):
        candidates += [w[:-3], w[:-3] + "e", w[:-4]]
    if w.endswith("ed"):
        candidates += [w[:-2], w[:-1]]
    found = [levels[c] for c in candidates if c in levels]
    return min(found, key=LEVELS.index) if found else None


def sentence_level(sentence, levels, to_base):
    worst = "A1"
    for i, token in enumerate(re.findall(r"[A-Za-z]+(?:'[a-z]+)?", sentence)):
        base = token.split("'")[0]
        if i > 0 and base[:1].isupper() and base != "I":
            continue  # nome próprio
        level = word_level(base, levels, to_base)
        if level is None:
            return None
        worst = max(worst, level, key=LEVELS.index)
    return worst


def theme_of(sentence):
    for name, pattern in THEMES:
        if re.search(pattern, sentence, re.I):
            return name
    return None


def classifiers(third_forms):
    v3 = "|".join(third_forms)
    return [
        ("R-SUBJ-IT", re.compile(r"^It's (?:raining|snowing|cold|hot|sunny|windy|cloudy|late|early|\w+ o'clock)\b")),
        ("R-THERE-BE", re.compile(r"^There (?:is|are|'s) ")),
        ("R-BE-AGE", re.compile(r"^(?:I'm|I am|He's|She's|He is|She is|My \w+ is) %s(?: years old)?\.$" % NUM)),
        ("R-BE-HAVE-FEEL", re.compile(r"^(?:I'm|I am) (?:very |so |really |a little )?(?:hungry|thirsty|cold|sleepy|tired|in a hurry|afraid|scared)\.$|^I have a (?:headache|cold|fever|toothache)\.$")),
        ("R-ART-JOB", re.compile(r"^(?:I'm|I am|He's|She's|He is|She is|My \w+ is) an? (?:%s)\.$" % JOBS)),
        ("R-PS-Q", re.compile(r"^(?:Do|Does) \w+ \w+.*\?$|^(?:Where|What|When|Why|How|Who|Which) (?:do|does) .*\?$")),
        ("R-PS-NEG", re.compile(r"^(?:I|You|We|They|He|She|My \w+) (?:don't|doesn't) \w+[^?]*\.$")),
        ("R-PC-NOW", re.compile(r"^(?:I'm|You're|He's|She's|We're|They're) \w+ing\b[^?]*\.$")),
        ("R-WO-FREQ-ADV", re.compile(r"^(?:I|You|We|They|He|She) (?:always|usually|often|never|sometimes|rarely) \w+[^?]*\.$")),
        ("R-PS-3S", re.compile(r"^(?:He|She|My (?:mother|father|brother|sister|wife|husband|friend|boss)) (?:%s)\b[^?]*\.$" % v3)),
        ("R-STATE-VERBS", re.compile(r"^I (?:know|need|want|like|understand|believe|love|hate|prefer) [^?]*\.$")),
    ]


def read_pairs():
    with zipfile.ZipFile(DATA / "manythings_por_eng" / "por-eng.zip") as z:
        text = z.read("por.txt").decode("utf-8")
    pairs = []
    for line in text.splitlines():
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        ids = re.findall(r"#(\d+)", parts[2])
        pairs.append({"en": parts[0].strip(), "pt": parts[1].strip(),
                      "en_id": int(ids[0]) if ids else None, "pt_id": int(ids[1]) if len(ids) > 1 else None})
    return pairs


def build_cue_pt(pairs, levels, to_base, linter, rules_by_regex, other_tense, rng, exclude, keep, fixes):
    """keep: frase já verificada → ID; entra antes do sorteio (assim uma exclusão
    não embaralha o tema inteiro). Uma frase sorteada ainda não tem ID, e check_ids()
    para o build. fixes: correções da verificação por frase em português (cefr antes
    do sorteio; add/remove depois)."""
    def eligible(en):
        if not 3 <= len(en.split()) <= 10 or other_tense.search(en) or linter.check(en):
            return None
        if not all(w.lower() in ED_OK for w in re.findall(r"\b\w+ed\b", en)):
            return None
        return sentence_level(en, levels, to_base)

    by_pt = defaultdict(list)
    for p in pairs:
        if not PT_PT.search(p["pt"]) and p["pt"] not in exclude:  # exclude: recusados na revisão
            by_pt[p["pt"]].append(p)
    pools = defaultdict(list)
    for pt, rows in by_pt.items():
        ens = list(dict.fromkeys(r["en"] for r in rows))
        level_list = [eligible(en) for en in ens]
        if any(l is None for l in level_list):
            continue  # se uma tradução fica fora, o gabarito ficaria incompleto
        rule = next((rid for rid, rx in rules_by_regex if rx.search(ens[0])), None)
        theme = theme_of(ens[0])
        if rule is None or theme is None:
            continue
        level = fixes.get(pt, {}).get("cefr") or min(level_list, key=LEVELS.index)
        pools[theme].append({"pt": pt, "theme": theme, "accepted": ens, "rule": rule, "level": level, "rows": rows})

    groups = {g["pt"]: g for pool in pools.values() for g in pool}
    missing = [pt for pt in keep if pt not in groups]
    if missing:
        raise SystemExit(f"frases fixadas que deixaram de ser elegíveis: {missing}")
    pinned = [groups[pt] for pt in keep]
    items, used_answers = [], [set(g["accepted"]) for g in pinned]
    for theme, quota in CUE_QUOTA.items():
        candidates = [g for g in pools[theme] if g["pt"] not in keep]
        rng.shuffle(candidates)
        candidates.sort(key=lambda g: -len(g["accepted"]))  # mais formas de dizer primeiro
        n_stretch = round(quota * STRETCH_SHARE)
        chosen, named, rules_seen = [], 0, Counter()
        for want_stretch, limit in ((False, quota - n_stretch), (True, quota)):
            wanted = (STRETCH_LEVEL,) if want_stretch else BASE_LEVELS
            for g in pinned:
                if g["theme"] == theme and g["level"] in wanted:
                    named += bool(NAMES.search(" ".join(g["accepted"])))
                    rules_seen[g["rule"]] += 1
                    chosen.append(g)
            if len(chosen) > limit:
                raise SystemExit(f"{theme}: frases fixadas demais para a cota de {'B1' if want_stretch else 'A1–A2'}")
            for g in candidates:
                if len(chosen) >= limit:
                    break
                if g in chosen or g["level"] not in wanted:
                    continue
                if any(set(g["accepted"]) & taken for taken in used_answers):
                    continue  # quase duplicata de um item já escolhido (em qualquer tema)
                if rules_seen[g["rule"]] >= 2:
                    continue  # variedade: no máximo 2 itens da mesma regra por tema
                is_named = bool(NAMES.search(" ".join(g["accepted"])))
                if is_named and named + 1 > MAX_NAME_SHARE * quota:
                    continue
                named += is_named
                rules_seen[g["rule"]] += 1
                used_answers.append(set(g["accepted"]))
                chosen.append(g)
        stray = [g["pt"] for g in pinned if g["theme"] == theme and g not in chosen]
        if stray:
            raise SystemExit(f"{theme}: frases fixadas fora do nível da lição: {stray}")
        for g in chosen:
            source = {"kind": "tatoeba", "license": "CC BY 2.0 FR",
                      "en_ids": sorted({r["en_id"] for r in g["rows"] if r["en_id"]}),
                      "pt_id": g["rows"][0]["pt_id"]}
            accepted = g["accepted"]
            fix = fixes.get(g["pt"])
            if fix:
                unknown = [a for a in fix.get("remove", []) if a not in accepted]
                if unknown:
                    raise SystemExit(f"cue_pt_fix: {g['pt']!r} não tem {unknown}")
                accepted = [a for a in accepted if a not in fix.get("remove", [])]
                seen = {normalize(a) for a in accepted}
                for a in fix.get("add", []):
                    if normalize(a) not in seen:  # "We're..." e "We are..." são a mesma resposta
                        accepted.append(a)
                        seen.add(normalize(a))
                source["fix"] = fix["ref"]
            items.append({"id": keep.get(g["pt"]), "type": "cue_pt", "theme": theme, "rule_ids": [g["rule"]], "cefr": g["level"],
                          "prompt": {"pt": g["pt"]}, "accepted": accepted, "source": source,
                          "ai_generated": False})
    return items


def map_rest(rest, subject):
    swap = {"my": subject["poss"], "me": subject["obj"], "myself": subject["refl"]}
    words = rest.split(" ")
    changed = any(w.lower() in swap for w in words)
    return " ".join(swap.get(w.lower(), w) for w in words), changed


def build_transforms(pairs, levels, to_base, linter, third, config):
    """Bases escolhidas a dedo (handwritten.json), conferidas contra o Tatoeba."""
    by_id = {p["en_id"]: p for p in pairs}
    pattern = re.compile(r"^I (%s) ([A-Za-z0-9:' ]+)\.$" % "|".join(config["ing"]))
    subjects = {s["cue"]: s for s in config["subjects"]}
    items = []
    for entry in config["bases"]:
        p = by_id.get(entry["en_id"])
        if p is None or p["en"] != entry["en"]:
            raise SystemExit(f"base {entry['en_id']} não confere com o Tatoeba: {entry['en']!r}")
        verb, rest = pattern.match(p["en"]).groups()
        if verb in AMBIGUOUS_PAST:
            raise SystemExit(f"verbo com passado igual à base exige presente garantido: {verb}")
        base = p["en"]
        level = sentence_level(base, levels, to_base)
        she = subjects["(she)"]
        she_rest, she_changed = map_rest(rest, she)
        steps = {
            "she": (base, "(she)", f"She {third[verb]} {she_rest}.", ["R-PS-3S"] + (["R-PRON-HIS-HER"] if she_changed else [])),
            "neg": (f"She {third[verb]} {she_rest}.", "(negative)", f"She doesn't {verb} {she_rest}.", ["R-PS-NEG"]),
            "q": (f"She doesn't {verb} {she_rest}.", "(question)", f"Does she {verb} {she_rest}?", ["R-PS-Q"]),
            "now": (base, "(right now)", f"I'm {config['ing'][verb]} {rest} right now.", ["R-PC-NOW"]),
        }
        for key, cue in (("bro", "(my brother)"), ("they", "(they)")):
            subj = subjects[cue]
            mapped, changed = map_rest(rest, subj)
            form = third[verb] if subj["third"] else verb
            steps[key] = (base, cue, f"{subj['subject']} {form} {mapped}.",
                          ["R-PS-3S"] + (["R-PRON-HIS-HER"] if changed and subj["third"] else []))
        for key in entry["steps"]:
            source_sentence, cue, target, rules = steps[key]
            accepted = [target] + entry.get("extra", {}).get(key, [])  # extra: formas revisadas a dedo, por passo
            if key == "now":  # a pista (right now) também se cumpre com o advérbio na frente
                accepted.append(f"Right now I'm {config['ing'][verb]} {rest}.")
            items.append({"id": entry["steps"][key], "type": "transform", "theme": entry["theme"], "rule_ids": rules, "cefr": level,
                          "prompt": {"from": source_sentence, "cue": cue}, "accepted": accepted,
                          "source": {"kind": "derived", "license": "CC BY 2.0 FR", "base": base, "base_en_id": p["en_id"]},
                          "ai_generated": False})
    return items


def build_handwritten(config):
    items = []
    for f in config["frames"]:
        item = {"id": f.get("id"), "type": "frame", "theme": f["theme"], "rule_ids": f["rule_ids"], "cefr": f["cefr"],
                "prompt": {"question": f["question"]}, "frames": f["frames"], "model_answer": f["model_answer"],
                "structure": f["structure"], "examples": f["examples"],
                "source": {"kind": "authored", "license": PROJECT_LICENSE, "by": "claude"}, "ai_generated": True}
        if f.get("linters_off"):
            item["linters_off"] = f["linters_off"]
        items.append(item)
    for c in config["chunks"]:
        items.append({"id": c.get("id"), "type": "chunk", "theme": c["theme"], "rule_ids": [], "cefr": c["cefr"],
                      "prompt": {"situation_pt": c["situation_pt"]}, "accepted": c["accepted"],
                      "source": {"kind": "authored", "license": PROJECT_LICENSE, "by": "claude"}, "ai_generated": True})
    return items


def check_ids(items, retired, previous):
    """Para o build se os IDs ferem as regras 3 e 4 da carga (docs/03). retired: IDs de retired_ids.
    previous: IDs do items.jsonl ainda em disco. É ele que acusa um item removido sem registro."""
    errors = [f"sem ID ou com ID fora do formato: {i['id']!r}, {i['prompt']}" for i in items if not ID_FORMAT.fullmatch(i["id"] or "")]
    used = Counter(i["id"] for i in items)
    errors += [f"ID repetido: {k}" for k, n in used.items() if k and n > 1]
    errors += [f"ID aposentado de volta na lição: {k}" for k in sorted(used.keys() & retired)]
    errors += [f"{k} saiu da lição sem entrar em retired_ids" for k in sorted(previous - used.keys() - retired)]
    if errors:
        known = [int(k[-3:]) for k in (used.keys() | retired | previous) - {None} if ID_FORMAT.fullmatch(k)]
        raise SystemExit("IDs da lição (data/README.md):\n  " + "\n  ".join(errors) + f"\nPróximo ID livre: W01-{max(known, default=0) + 1:03d}")


def structure_variants(structure):
    """Cada forma de dizer a estrutura, com as lacunas preenchidas por STRUCTURE_FILL:
    "He's/She's a/an [job]." → "He's a backend developer.", "She's a backend developer."
    "A / B" separa estruturas inteiras; a/an fica em "a", porque o valor típico decide."""
    variants = []
    for alt in structure.split(" / "):
        choices = []
        for part in re.split(r"(\[[^\]]+\]|\S*/\S*)", alt.strip().replace("a/an ", "a ")):
            if part.startswith("["):
                label = part[1:-1]
                choices.append(label.split("/") if "/" in label else [STRUCTURE_FILL[label]])
            else:
                choices.append(part.split("/") if "/" in part else [part])
        variants += ["".join(c) for c in itertools.product(*choices)]
    return variants


def add_registers(items):
    """Grava em cada item o registro dos bons exemplos. O que não está em registers.json é neutral."""
    labels = json.loads((PACK / "registers.json").read_text(encoding="utf-8"))
    problems = [f"registers.json: seção desconhecida {k!r}" for k in labels if k not in ("note", "formal", "informal", "notes")]
    problems += [f"registers.json: {s!r} em formal e informal" for s in sorted(labels["formal"].keys() & labels["informal"].keys())]
    problems += [f"registers.json: {s!r} sem fonte" for r in ("formal", "informal") for s, src in labels[r].items() if not src.strip()]
    by_sentence = {s: register for register in ("formal", "informal") for s in labels[register]}
    notes = labels.get("notes", {})
    problems += [f"registers.json: nota de {s!r} sem en ou pt" for s, n in notes.items() if not (n.get("en") and n.get("pt"))]
    used = set()
    for item in items:
        forms = item.get("accepted", []) + ([item["model_answer"]] if "model_answer" in item else []) + item.get("examples", [])
        item["registers"] = {s: by_sentence.get(s, "neutral") for s in forms}
        item["notes"] = {s: notes[s] for s in forms if s in notes}
        used.update(forms)
        # A resposta destacada é sempre neutral: a primeira forma neutra aceita ou a resposta modelo.
        if "model_answer" in item and item["registers"][item["model_answer"]] != "neutral":
            problems.append(f"{item['id']}: a resposta modelo {item['model_answer']!r} não é neutral")
        accepted = item.get("accepted", [])
        first_neutral = next((s for s in accepted if item["registers"][s] == "neutral"), None)
        if first_neutral is None and accepted:
            problems.append(f"{item['id']}: nenhuma forma aceita é neutral")
        elif accepted:
            accepted.remove(first_neutral)
            accepted.insert(0, first_neutral)
    problems += [f"registers.json: {s!r} não está na lição" for s in by_sentence if s not in used]
    return problems + [f"registers.json: nota de {s!r}, que não está na lição" for s in notes if s not in used]


def check(items, rule_ids, linter):
    problems = []
    for item in items:
        if not item["source"].get("license"):
            problems.append(f"{item['id']}: sem source.license")
        for rid in item["rule_ids"]:
            if rid not in rule_ids:
                problems.append(f"{item['id']}: regra inexistente {rid}")
        sentences = item.get("accepted", []) + ([item["model_answer"]] if "model_answer" in item else []) + item.get("examples", [])
        for sentence in sentences:
            for hit in linter.check(sentence.replace("...", "")):
                if hit["linter"] in item.get("linters_off", []):
                    continue
                problems.append(f"{item['id']}: regra fixa {hit['linter']} disparou em {sentence!r}")
        if item["type"] == "frame":
            for frame in item["frames"]:
                compile_frame(frame)
            for sentence in [item["model_answer"]] + item["examples"]:
                if not any(matches(f, sentence) for f in item["frames"]):
                    problems.append(f"{item['id']}: {sentence!r} não casa com nenhum molde")
            for structure in item["structure"]:
                try:
                    variants = structure_variants(structure)
                except KeyError as e:
                    problems.append(f"{item['id']}: lacuna sem valor típico em STRUCTURE_FILL: {e}")
                    continue
                for variant in variants:
                    blocked = [h for h in linter.check(variant) if h["linter"] not in item.get("linters_off", [])]
                    if blocked or not any(matches(f, variant) for f in item["frames"]):
                        problems.append(f"{item['id']}: a estrutura {structure!r} preenchida ({variant!r}) não é aceita")
    return problems


def render_review(items):
    lines = ["# Lição 1 (semana 1 na linha do tempo): revisão", "", "Gerado por `python/fluency/content/build_week01.py`. Não edite à mão.", ""]
    titles = {"cue_pt": "Pista em português → fala em inglês", "transform": "Transformações",
              "frame": "Perguntas pessoais (moldes)", "chunk": "Frases-ponte (entrevista e reunião)"}
    cell = lambda s: str(s).replace("|", "/")
    def forms(item, sentences):
        label = lambda s: "" if item["registers"][s] == "neutral" else f" *({item['registers'][s]})*"
        note = lambda s: f" [{item['notes'][s]['en']}]" if s in item["notes"] else ""
        return [f"{s}{label(s)}{note(s)}" for s in sentences]
    for kind, title in titles.items():
        group = [i for i in items if i["type"] == kind]
        lines += [f"## {title} ({len(group)})", ""]
        if kind == "cue_pt":
            lines += ["| ID | Tema | PT | Aceitas | Regra | CEFR |", "|---|---|---|---|---|---|"]
            lines += [f"| {i['id']} | {i['theme']} | {i['prompt']['pt']} | {' / '.join(forms(i, i['accepted']))} | {', '.join(i['rule_ids'])} | {i['cefr']} |" for i in group]
        elif kind == "transform":
            lines += ["| ID | De | Pista | Aceitas | Regra |", "|---|---|---|---|---|"]
            lines += [f"| {i['id']} | {i['prompt']['from']} | {i['prompt']['cue']} | {' / '.join(forms(i, i['accepted']))} | {', '.join(i['rule_ids'])} |" for i in group]
        elif kind == "frame":
            lines += ["| ID | Tema | Pergunta | Moldes | Estrutura | Bons exemplos | Regra |", "|---|---|---|---|---|---|---|"]
            lines += [f"| {i['id']} | {i['theme']} | {i['prompt']['question']} | {'<br>'.join(cell(f) for f in i['frames'])} | "
                      f"{'<br>'.join(cell(s) for s in i['structure'])} | {'<br>'.join(forms(i, [i['model_answer']] + i['examples']))} | "
                      f"{', '.join(i['rule_ids'])} |" for i in group]
        else:
            lines += ["| ID | Situação | Aceitas |", "|---|---|---|"]
            lines += [f"| {i['id']} | {i['prompt']['situation_pt']} | {' / '.join(forms(i, i['accepted']))} |" for i in group]
        lines.append("")
    return "\n".join(lines)


def main():
    rng = random.Random(SEED)
    config = json.loads((PACK / "handwritten.json").read_text(encoding="utf-8"))
    third, to_base, third_forms, past_forms = load_verbs()
    levels = load_levels()
    linter = Linter()
    pairs = read_pairs()

    exclude = {e["pt"] for e in config.get("cue_pt_exclude", [])}
    keep = {e["pt"]: e["id"] for e in config.get("cue_pt_keep", [])}
    fixes = {e["pt"]: e for e in config.get("cue_pt_fix", [])}
    items = (build_cue_pt(pairs, levels, to_base, linter, classifiers(third_forms), other_tense_regex(past_forms), rng,
                          exclude, keep, fixes)
             + build_transforms(pairs, levels, to_base, linter, third, config["transform"])
             + build_handwritten(config))
    previous = PACK / "items.jsonl"
    previous_ids = {json.loads(l)["id"] for l in previous.read_text(encoding="utf-8").splitlines() if l.strip()} if previous.exists() else set()
    check_ids(items, {e["id"] for e in config.get("retired_ids", [])}, previous_ids)
    items.sort(key=lambda i: i["id"])
    order = ["id", "type", "theme", "rule_ids", "cefr", "prompt", "accepted", "frames", "linters_off", "model_answer",
             "structure", "examples", "source", "ai_generated", "status"]
    items = [{k: i[k] for k in order if k in i} for i in items]

    problems = check(items, load_rules(), linter)
    problems += add_registers(items)
    in_lesson = {i["prompt"]["pt"] for i in items if i["type"] == "cue_pt"}
    problems += [f"cue_pt_fix de uma frase fora da lição: {pt!r}" for pt in fixes if pt not in in_lesson]
    # O status vem de handwritten.json (decisão do usuário); com qualquer problema, a lição volta a draft.
    status = config.get("status", "draft") if not problems else "draft"
    for item in items:
        item["status"] = status
    with open(PACK / "items.jsonl", "w", encoding="utf-8") as f:
        for item in items:
            f.write(json.dumps(item, ensure_ascii=False, separators=(",", ":")) + "\n")
    (PACK / "REVIEW.md").write_text(render_review(items), encoding="utf-8")

    print(f"itens: {len(items)} | {dict(Counter(i['type'] for i in items))}")
    print(f"temas: {dict(Counter(i['theme'] for i in items))}")
    print(f"CEFR: {dict(Counter(i['cefr'] for i in items))}")
    print(f"regras: {dict(Counter(r for i in items for r in i['rule_ids']))}")
    for p in problems:
        print("PROBLEMA", p)


if __name__ == "__main__":
    main()
