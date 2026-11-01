"""judge_item: os 4 tipos, hesitações, vazio, reticências, conflito e a volta das medições (docs/03 e docs/07, item 61)."""

import json
from collections import Counter

import pytest

from conftest import BATTERIES, LESSON, ROOT
from fluency.judge.frames import judge, via_open_slot
from fluency.judge.item import judge_item, strip_hesitations
from fluency.judge.lint import Linter

LINTER = Linter()
ITEMS = {i["id"]: i for i in map(json.loads, (ROOT / LESSON / "items.jsonl").read_text(encoding="utf-8").splitlines())}
ONE_OF_EACH = ["W01-001", "W01-026", "W01-051", "W01-076"]
LIST_TYPES = ["W01-001", "W01-026", "W01-076"]


def run(item_id, answer):
    return judge_item(ITEMS[item_id], answer, LINTER)


def synthetic(item_type, accepted, **fields):
    return {"id": "X-1", "type": item_type, "accepted": accepted, **fields}


def forms_of(item):
    return item.get("accepted", []) + ([item["model_answer"]] if "model_answer" in item else []) + item.get("examples", [])


# Hesitações


@pytest.mark.parametrize("text, expected", [
    ("Um, he work from home.", "he work from home."),
    ("um he work", "he work"),
    ("UH, he work", "he work"),
    ("He, um, work.", "He work."),
    ("He um work.", "He work."),
    ("I work, uh at home.", "I work at home."),
    ("Um, uh, I work.", "I work."),
    ("Um... where you work?", "where you work?"),
    ("Um. He work.", "He work."),
    ("um - he work", "he work"),
    ("um — he work", "he work"),
    ("Where you work, um?", "Where you work?"),
    ("He works, um.", "He works."),
])
def test_hesitacao_sai_com_a_virgula_junto(text, expected):
    assert strip_hesitations(text) == expected


@pytest.mark.parametrize("text", [
    "I have an umbrella.", "My mum is home.", "Uh-huh.", "um-hum", "yum", "Uhura", "plum, please", "  espaços   ficam  ", "",
])
def test_o_que_nao_e_hesitacao_volta_identico(text):
    assert strip_hesitations(text) == text


@pytest.mark.parametrize("item_id", ONE_OF_EACH)
@pytest.mark.parametrize("answer", ["Um, he work from home.", "He, uh, work from home.", "um he work from home"])
def test_regra_fixa_pega_depois_da_hesitacao_nos_4_tipos(item_id, answer):
    verdict = run(item_id, answer)
    assert verdict["result"] == "errado"
    assert [h["linter"] for h in verdict["hits"]] == ["LN-3S-MISSING"]


def test_pergunta_com_hesitacao_ainda_e_pergunta():
    for answer in ("Um, where you work?", "Where, um, you work?", "Where you work, um?", "Um... where you work?"):
        assert [h["linter"] for h in run("W01-001", answer)["hits"]] == ["LN-WH-NO-AUX"], answer


def test_achados_contam_na_resposta_sem_hesitacoes():
    hit = run("W01-001", "Um, he work from home.")["hits"][0]
    assert (hit["span"], hit["start"], hit["end"]) == ("he work", 0, 7)


@pytest.mark.parametrize("item_id", ONE_OF_EACH)
def test_forma_certa_com_hesitacao_continua_certa(item_id):
    form = forms_of(ITEMS[item_id])[0]
    assert run(item_id, f"Um, {form}") == run(item_id, form)


def test_conteudo_nao_tem_hesitacao():
    """Uma forma com uh ou um nunca casaria, porque a hesitação sai da resposta antes de comparar."""
    for item in ITEMS.values():
        for text in forms_of(item) + item.get("frames", []):
            assert strip_hesitations(text) == text, f"{item['id']}: {text}"


# Vazio


@pytest.mark.parametrize("item_id", ONE_OF_EACH)
@pytest.mark.parametrize("answer", ["", "   ", "\n", ".", "...", "?", "Um", "um.", "Um, uh.", "uh, um, uh", "—"])
def test_vazio_e_nao_reconhecido_em_todos_os_tipos(item_id, answer):
    assert run(item_id, answer) == {"result": "nao_reconhecido", "hits": [], "conflict": False, "review": ["nao_reconhecido"]}


# Fora da lista


@pytest.mark.parametrize("item_id, result, review", [
    ("W01-001", "nao_reconhecido", ["nao_reconhecido"]),
    ("W01-076", "nao_reconhecido", ["nao_reconhecido"]),
    ("W01-051", "nao_reconhecido", ["nao_reconhecido"]),
    ("W01-026", "errado", []),
])
def test_fora_da_lista_e_sem_regra(item_id, result, review):
    assert run(item_id, "Banana banana banana.") == {"result": result, "hits": [], "conflict": False, "review": review}


# A lista, pelo normalizador


@pytest.mark.parametrize("answer", ["I need to sleep", "i NEED to sleep!", "I  need, to sleep."])
def test_lista_compara_pelo_normalizador(answer):
    assert run("W01-001", answer)["result"] == "certo"


def test_contracao_sem_ambiguidade_iguala():
    assert run("W01-027", "She does not work at home.")["result"] == "certo"


# Reticências


@pytest.mark.parametrize("item_id, answer", [
    ("W01-078", "Just to clarify, the deadline is Friday."),
    ("W01-078", "Just to clarify"),
    ("W01-078", "Just to clarify, ..."),
    ("W01-078", "So you're asking about the deadline, right?"),
    ("W01-078", "So you are asking right"),
    ("W01-082", "I'd say it depends."),
    ("W01-082", "i would say it depends"),
])
def test_reticencias_aceitam_continuacao_e_vao_a_revisao(item_id, answer):
    assert run(item_id, answer) == {"result": "certo", "hits": [], "conflict": False, "review": ["reticencias"]}


@pytest.mark.parametrize("item_id, answer", [
    ("W01-078", "Just to"),
    ("W01-078", "So you're asking about the deadline"),
    ("W01-078", "You're asking about the deadline, right?"),
    ("W01-082", "I thin"),
    ("W01-082", "Well, I think it depends."),
    ("W01-082", "I thinker it depends."),
])
def test_reticencias_pedem_as_palavras_fixas_inteiras_e_na_ordem(item_id, answer):
    assert run(item_id, answer)["result"] == "nao_reconhecido"


def test_reticencias_em_qualquer_posicao():
    item = synthetic("chunk", ["... and so on ... right ...", "... at the end", "start ... middle ... end"])
    certo = {"result": "certo", "hits": [], "conflict": False, "review": ["reticencias"]}
    for answer in ("and so on right", "well and so on we are right ok", "at the end", "we got here at the end", "start middle end", "start x middle y end"):
        assert judge_item(item, answer, LINTER) == certo, answer
    for answer in ("right and so on", "start end middle", "start middle", "at the end now"):
        assert judge_item(item, answer, LINTER)["result"] == "nao_reconhecido", answer


def test_reticencias_nao_deixam_o_fim_pegar_palavra_do_comeco():
    item = synthetic("chunk", ["so ... so"])
    assert judge_item(item, "so so", LINTER)["result"] == "certo"
    assert judge_item(item, "so", LINTER)["result"] == "nao_reconhecido"


def test_forma_literal_vence_as_reticencias():
    """W01-080 tem as duas: a forma fechada não vai à revisão."""
    assert run("W01-080", "Let me give you an example.")["review"] == []
    assert run("W01-080", "For example, I use Elixir.")["review"] == ["reticencias"]


def test_item_de_transformacao_tambem_aceita_reticencias():
    item = synthetic("transform", ["She works ..."])
    assert judge_item(item, "She works at home", LINTER)["review"] == ["reticencias"]


# Regras fixas e conflito


def test_regra_e_reticencias_dao_conflito():
    verdict = run("W01-082", "I think he work from home.")
    assert verdict["result"] == "errado" and verdict["conflict"] and verdict["review"] == ["conflito"]


@pytest.mark.parametrize("item_type", ["cue_pt", "transform", "chunk"])
def test_regra_e_lista_dao_conflito(item_type):
    verdict = judge_item(synthetic(item_type, ["He work from home."]), "He work from home.", LINTER)
    assert verdict["result"] == "errado" and verdict["conflict"] and verdict["review"] == ["conflito"]
    assert [h["linter"] for h in verdict["hits"]] == ["LN-3S-MISSING"]


def test_regra_sem_a_lista_nao_e_conflito():
    verdict = run("W01-026", "She work at home.")
    assert verdict["result"] == "errado" and not verdict["conflict"] and verdict["review"] == []


def test_regra_e_molde_dao_conflito():
    verdict = run("W01-051", "I'm a engineer.")
    assert verdict["result"] == "errado" and verdict["conflict"] and verdict["review"] == ["conflito"]


@pytest.mark.parametrize("item_type", ["cue_pt", "transform", "chunk"])
def test_linters_off_vale_nos_tipos_de_lista(item_type):
    item = synthetic(item_type, ["He work from home."], linters_off=["LN-3S-MISSING"])
    assert judge_item(item, "He work from home.", LINTER) == {"result": "certo", "hits": [], "conflict": False, "review": []}


def test_linters_off_no_item_frame_real():
    assert run("W01-069", "I have 8 years.")["result"] == "nao_reconhecido"
    assert run("W01-051", "I have 8 years.")["result"] == "errado"


def test_tipo_desconhecido_para():
    with pytest.raises(ValueError, match="tipo desconhecido"):
        judge_item(synthetic("outro", ["x"]), "x", LINTER)


# Moldes: o mesmo que frames.judge


@pytest.mark.parametrize("battery", BATTERIES)
def test_igual_a_frames_judge_nas_baterias(battery):
    rows = [json.loads(line) for line in (ROOT / LESSON / battery).read_text(encoding="utf-8").splitlines() if line.strip()]
    for row in rows:
        item = ITEMS[row["id"]]
        result, hits, conflict = judge(item["frames"], row["answer"], LINTER, item.get("linters_off", ()))
        verdict = run(row["id"], row["answer"])
        assert (verdict["result"], verdict["hits"], verdict["conflict"]) == (result, hits, conflict), row["answer"]
        open_slot = result == "certo" and via_open_slot(item["frames"], row["answer"])
        assert ("lacuna_aberta" in verdict["review"]) == open_slot, row["answer"]
        assert ("conflito" in verdict["review"]) == conflict, row["answer"]
        assert ("nao_reconhecido" in verdict["review"]) == (result == "nao_reconhecido"), row["answer"]


def test_medida_da_bateria_cega_nova_nao_muda():
    rows = [json.loads(line) for line in (ROOT / LESSON / "frame-battery-blind-2.jsonl").read_text(encoding="utf-8").splitlines() if line.strip()]
    counts = Counter((row["expected"], run(row["id"], row["answer"])["result"]) for row in rows)
    assert [counts["correct", r] for r in ("certo", "nao_reconhecido", "errado")] == [202, 198, 0]
    assert [counts["wrong", r] for r in ("errado", "nao_reconhecido", "certo")] == [26, 163, 11]


# O conteúdo


@pytest.mark.parametrize("item_id", sorted(ITEMS))
def test_toda_forma_do_conteudo_da_certo(item_id):
    item = ITEMS[item_id]
    for form in forms_of(item):
        verdict = run(item_id, form)
        assert verdict["result"] == "certo" and verdict["hits"] == [], form
        if item["type"] != "frame":
            assert verdict["review"] == (["reticencias"] if "..." in form else []), form


def test_reticencias_so_com_os_tres_pontos_ascii():
    """O judge_item só reconhece "...": um "…" no conteúdo nunca aceitaria continuação."""
    for item in ITEMS.values():
        assert "…" not in " ".join(forms_of(item)), item["id"]
