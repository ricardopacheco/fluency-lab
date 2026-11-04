"""data/contracts/speech/v1.json contra o serviço de verdade: cada exemplo, com os hashes e os tempos conferidos pelo
formato, e as fixtures conferidas contra o gerador."""

import base64
import re
import threading

import pytest

import flac_writer
from fluency.services.speech import Limits
from fluency.speech.engines import ROLES
from fluency.speech.streaminfo import FORMAT
from speech_support import CONTRACT, FIXTURES, FailingEngine, encode_script, failing_loader, fixture, loader_of, running

VALUES, VOLATILE = CONTRACT["values"], CONTRACT["volatile"]


@pytest.fixture(scope="module")
def ready():
    with running() as client:
        yield client


@pytest.fixture(scope="module")
def loading():
    gate = threading.Event()

    def slow(name):
        gate.wait(30)
        raise OSError("o teste acabou")

    with running(loader=slow, wait=False) as client:
        yield client
        gate.set()


@pytest.fixture(scope="module")
def unavailable():
    with running(loader=failing_loader) as client:
        yield client


@pytest.fixture(scope="module")
def failing():
    with running(loader=loader_of(FailingEngine())) as client:
        yield client


def call(client, example):
    if example["method"] == "GET":
        return client.get(example["path"])
    request = example["request"]
    headers = {"content-type": request["content_type"]}
    if "fake_transcript" in request:
        headers["x-fake-transcript"] = encode_script(request["fake_transcript"])
    if "fake_transcript_header" in request:
        headers["x-fake-transcript"] = request["fake_transcript_header"]
    body = request["body"]
    if "fixture" in body:
        content = fixture(body["fixture"])
    elif "utf8" in body:
        content = body["utf8"].encode("utf-8")
    else:
        content = b"x" * body["filler_bytes"]
    return client.post(example["path"], content=content, headers=headers)


def check_volatile(sample, real, service):
    """Os campos que mudam com o código e o motor: o formato e o valor deste serviço, não o valor da amostra."""
    sample, real = dict(sample), dict(real)
    if sample.get("speech_code_sha256") is not None:
        assert re.fullmatch(VOLATILE["speech_code_sha256"], sample.pop("speech_code_sha256"))
        assert real.pop("speech_code_sha256") == service.code_sha256
    if sample.get("config_sha256") is not None:
        assert re.fullmatch(VOLATILE["config_sha256"], sample.pop("config_sha256"))
        assert real.pop("config_sha256") == service.status.identity["config_sha256"]
    if "timing_ms" in sample:
        sample.pop("timing_ms")
        timing = real.pop("timing_ms")
        assert list(timing) == VALUES["timing_ms"]
        assert all(type(v) is int and v >= 0 for v in timing.values())
    if "problems" in sample:
        for problems in (sample.pop("problems"), real.pop("problems")):
            assert problems and all(isinstance(p, str) and p for p in problems)
    return sample, real


@pytest.mark.parametrize("example", CONTRACT["examples"], ids=lambda e: e["name"])
def test_exemplo_contra_o_servico(example, request):
    client = request.getfixturevalue(example["state"])
    response = call(client, example)
    assert response.status_code == example["status"], response.text
    sample, real = check_volatile(example["response"], response.json(), client.app.state.service)
    assert real == sample


def test_indisponivel_diz_o_problema_do_exemplo(unavailable):
    example = next(e for e in CONTRACT["examples"] if e["state"] == "unavailable")
    assert call(unavailable, example).json()["problems"] == example["response"]["problems"]


def test_cobre_os_codigos_e_os_valores():
    examples = CONTRACT["examples"]
    assert {(e["path"], e["status"]) for e in examples} == {
        ("/v1/transcribe", 200), ("/v1/transcribe", 413), ("/v1/transcribe", 415), ("/v1/transcribe", 422),
        ("/v1/transcribe", 500), ("/v1/transcribe", 503), ("/v1/health", 200), ("/v1/health", 503)}
    errors = [e["response"] for e in examples if "error" in e["response"]]
    assert {r["error"] for r in errors} == set(VALUES["error"])
    assert {r["reason"] for r in errors if r["error"] == "invalid_audio"} == set(VALUES["invalid_audio"])
    assert {r["reason"] for r in errors if r["error"] == "invalid_fake_transcript"} <= set(VALUES["invalid_fake_transcript"])
    health = [e["response"]["status"] for e in examples if e["path"] == "/v1/health"]
    assert set(health) == set(VALUES["status"])
    assert set(CONTRACT["states"]) == {e["state"] for e in examples}


def test_campos_das_respostas():
    fields = CONTRACT["fields"]
    for example in CONTRACT["examples"]:
        response = example["response"]
        if example["path"] == "/v1/health":
            assert set(response) <= set(fields["health"]), example["name"]
        elif example["status"] == 200:
            assert set(response) == set(fields["transcribed"])
            assert set(response["audio"]) == set(fields["audio"])
            for role in ROLES:
                assert set(response[role]) == set(fields["transcription"])
                assert all(set(w) == set(fields["word"]) for w in response[role]["words"])
        else:
            assert set(response) <= set(fields["error"]), example["name"]


def test_regra_das_palavras_nos_exemplos():
    """O que o contrato promete vale nos próprios exemplos: tempos dentro da duração, em ordem, e o texto é as palavras
    juntadas por um espaço."""
    transcribed = [e["response"] for e in CONTRACT["examples"] if e["status"] == 200 and e["path"] == "/v1/transcribe"]
    assert transcribed
    for response in transcribed:
        duration = response["audio"]["duration_ms"]
        for role in ROLES:
            words, previous = response[role]["words"], 0
            for w in words:
                assert previous <= w["start_ms"] <= w["end_ms"] <= duration
                assert w["word"] and not any(c.isspace() for c in w["word"])
                previous = w["end_ms"]
            assert response[role]["text"] == " ".join(w["word"] for w in words)


def test_limites_e_formato_sao_os_do_servico():
    limits = dict(CONTRACT["limits"])
    assert "SPEECH_MAX_DURATION_MS" in limits.pop("note")
    assert limits == Limits().as_dict()
    filler = next(e for e in CONTRACT["examples"] if e["status"] == 413)
    assert filler["request"]["body"]["filler_bytes"] == Limits().body_max_bytes + 1
    audio = {k: v for k, v in CONTRACT["audio"].items() if k in FORMAT}
    assert audio == FORMAT and CONTRACT["audio"]["content_type"] == "audio/flac"


def test_exemplo_do_cabecalho_e_o_json_em_base64url(ready):
    example = CONTRACT["fake_transcript"]["example"]
    encoded = base64.urlsafe_b64encode(example["json"].encode("utf-8")).decode("ascii").rstrip("=")
    assert encoded == example["header_value"]
    response = ready.post("/v1/transcribe", content=fixture("silence-1500ms.flac"),
                          headers={"content-type": "audio/flac", "x-fake-transcript": example["header_value"]})
    assert response.status_code == 200
    assert (response.json()["display"]["text"], response.json()["proof"]["text"]) == ("She works at home.", "She work at home.")


def test_fixtures_saem_do_gerador():
    """As fixtures commitadas são as do gerador, byte a byte: só silêncio e senoide, nunca voz."""
    generated = flac_writer.fixtures()
    on_disk = {p.name for p in FIXTURES.iterdir()}
    listed = set(CONTRACT["fixtures"]) - {"note"}
    assert on_disk == set(generated) == listed
    for name, data in generated.items():
        assert fixture(name) == data, f"{name} difere do gerador: rode tests/flac_writer.py"


def test_fixtures_sao_pequenas():
    assert sum(p.stat().st_size for p in FIXTURES.iterdir()) < 64 * 1024
