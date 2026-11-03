"""data/contracts/judge/v1.json contra o serviço de verdade: cada exemplo, com a versão e o hash conferidos pelo formato."""

import json
import re

import pytest
from fastapi.testclient import TestClient

from conftest import ROOT, clone_pack, point_current
from fluency.content.make_pack import judge_code_digest
from fluency.services.judge import Limits, create_app

CONTRACT = json.loads((ROOT / "data/contracts/judge/v1.json").read_text(encoding="utf-8"))
VERSION = "2026.01.01-1"
BAD = "2026.01.01-2"
# Vai sempre junto de pack_version (volatile), e os dois são null juntos.
WITH_VERSION = "content_sha256"


def corrupt(folder):
    path = folder / "content/frames/slots.json"
    path.write_text(path.read_text(encoding="utf-8") + " ", encoding="utf-8")


@pytest.fixture(scope="module")
def packs(built_pack, tmp_path_factory):
    folder = tmp_path_factory.mktemp("contract-packs")
    clone_pack(built_pack[1], folder, VERSION)
    clone_pack(built_pack[1], folder, BAD)
    corrupt(folder / BAD)
    point_current(folder, VERSION)
    return folder


@pytest.fixture(scope="module")
def loaded(packs):
    with TestClient(create_app(packs / "current")) as client:
        yield client


@pytest.fixture(scope="module")
def no_pack(packs):
    with TestClient(create_app(packs / "nao-existe")) as client:
        yield client


@pytest.fixture
def current_altered(packs):
    point_current(packs, BAD)
    with TestClient(create_app(packs / VERSION)) as client:
        client.app.state.service.pack_dir = packs / "current"
        yield client
    point_current(packs, VERSION)


def call(client, example):
    if "raw_body_bytes" in example:
        return client.post(example["path"], content=b"x" * example["raw_body_bytes"], headers={"content-type": "application/json"})
    return client.request(example["method"], example["path"], json=example.get("request"))


def content_of(folder):
    return json.loads((folder / "manifest.json").read_text(encoding="utf-8"))["content_sha256"]


def check_volatile(sample, real, expected_version, expected_content):
    """Os campos que mudam com o pacote: o formato e o valor deste serviço, não o valor da amostra."""
    volatile = CONTRACT["volatile"]
    sample, real = dict(sample), dict(real)
    if "pack_version" in sample and sample["pack_version"] is not None:
        assert re.fullmatch(volatile["pack_version"], sample["pack_version"])
        assert real.pop("pack_version") == expected_version
        sample.pop("pack_version")
        assert re.fullmatch(volatile["content_sha256"], sample.pop("content_sha256"))
        assert real.pop("content_sha256") == expected_content
    if "judge_code_sha256" in sample:
        assert re.fullmatch(volatile["judge_code_sha256"], sample.pop("judge_code_sha256"))
        assert real.pop("judge_code_sha256") == judge_code_digest()
    if "problems" in sample:
        for problems in (sample.pop("problems"), real.pop("problems")):
            assert problems and all(isinstance(p, str) and p for p in problems)
    return sample, real


@pytest.mark.parametrize("example", CONTRACT["examples"], ids=lambda e: e["name"])
def test_exemplo_contra_o_servico(example, request):
    client = request.getfixturevalue(example["state"])
    response = call(client, example)
    assert response.status_code == example["status"], response.text
    content = content_of(request.getfixturevalue("packs") / VERSION)
    sample, real = check_volatile(example["response"], response.json(), VERSION, content)
    assert real == sample


def test_rejeicao_diz_o_problema_do_exemplo(current_altered):
    example = next(e for e in CONTRACT["examples"] if e["state"] == "current_altered")
    assert current_altered.post(example["path"]).json()["problems"] == example["response"]["problems"]


def test_cobre_os_4_tipos_em_item_real_da_licao_1():
    items = {i["id"]: i for i in map(json.loads, (ROOT / "data/content/packs/week-01/items.jsonl").read_text(encoding="utf-8").splitlines())}
    judged = [e for e in CONTRACT["examples"] if e["path"] == "/v1/judge" and e["status"] == 200]
    assert {items[e["request"]["item_id"]]["type"] for e in judged} == {"cue_pt", "transform", "frame", "chunk"}
    assert {e["response"]["result"] for e in judged} == set(CONTRACT["values"]["result"])
    assert {reason for e in judged for reason in e["response"]["review"]} == set(CONTRACT["values"]["review"])
    for example in judged:
        assert set(example["response"]) == set(CONTRACT["fields"]["judged"])
        for hit in example["response"]["hits"]:
            assert set(hit) == set(CONTRACT["fields"]["hit"])


def test_cobre_os_codigos():
    assert {(e["path"], e["status"]) for e in CONTRACT["examples"]} == {
        ("/v1/judge", 200), ("/v1/judge", 404), ("/v1/judge", 413), ("/v1/judge", 422), ("/v1/judge", 503),
        ("/v1/health", 200), ("/v1/health", 503), ("/v1/reload", 200), ("/v1/reload", 409)}


def test_content_sha256_vai_junto_da_versao_em_toda_resposta():
    """Regra 8 da carga: onde vai pack_version, vai content_sha256, e os dois são null juntos."""
    for example in CONTRACT["examples"]:
        response = example["response"]
        assert ("pack_version" in response) == (WITH_VERSION in response), example["name"]
        if "pack_version" in response:
            assert (response["pack_version"] is None) == (response[WITH_VERSION] is None), example["name"]
    assert WITH_VERSION in CONTRACT["volatile"]


def test_limites_sao_os_padroes_do_servico():
    limits = dict(CONTRACT["limits"])
    assert "JUDGE_ANSWER_MAX_CHARS" in limits.pop("note")
    assert limits == Limits().as_dict()
    for name in ("answer_max_chars", "word_max_chars", "item_id_max_chars"):
        assert Limits.variable(name) in CONTRACT["limits"]["note"]
    examples = {e["name"]: e for e in CONTRACT["examples"]}
    assert examples["corpo acima do limite: recusado antes de ser lido"]["raw_body_bytes"] == Limits().body_max_bytes + 1
    assert len(examples["resposta acima do limite"]["request"]["answer"]) == Limits().answer_max_chars + 1
