"""O serviço HTTP de transcrição, de verdade, com o TestClient do FastAPI e o motor roteirizado. Só áudio sintético."""

import base64
import json
import logging
import os
import socket
import subprocess
import sys
import threading
import time

import httpx
import pytest

import flac_writer as fw
from conftest import ROOT
from fluency.services.speech import ConfigError, Limits, create_app, engine_from_env
from fluency.speech import engines, speech_code_digest
from fluency.speech.words import Word
from speech_support import (SENTINEL, FailingEngine, SlowEngine, WordsEngine, encode_script, failing_loader, fixture,
                            loader_of, post, running, script_header)

DEFAULT = Limits()
SILENCE = "silence-1500ms.flac"


@pytest.fixture(autouse=True)
def clean_env(monkeypatch):
    for name in ("SPEECH_ENGINE", "SPEECH_MAX_DURATION_MS"):
        monkeypatch.delenv(name, raising=False)


@pytest.fixture
def client():
    with running() as c:
        yield c


def at_body_limit(limits):
    """Um FLAC válido de 60 s com o tamanho exato do limite do corpo, completado por um bloco PADDING."""
    base = fw.encode([fw.silence(limits.max_duration_ms)])
    return fw.encode([fw.silence(limits.max_duration_ms)], padding=limits.body_max_bytes - len(base) - 4)


# Limites


def test_padroes():
    assert DEFAULT.max_duration_ms == 60_000
    assert DEFAULT.body_max_bytes == 60_000 * 34 + 65_536 == 2_105_536


def test_corpo_no_limite_passa_e_acima_nao(client):
    body = at_body_limit(DEFAULT)
    assert len(body) == DEFAULT.body_max_bytes
    assert post(client, body).status_code == 200
    response = post(client, body + b"x")
    assert response.status_code == 413
    assert response.json() == {"error": "body_too_large", "body_max_bytes": DEFAULT.body_max_bytes}


def test_o_pior_flac_de_60_s_cabe_no_corpo():
    """Só com subquadros VERBATIM (as amostras cruas) e quadros de 1.152 amostras, os menores dos níveis da libFLAC."""
    noise = [((n * 7919) % 65536) - 32768 for n in range(DEFAULT.max_duration_ms * 16)]
    assert len(fw.encode([noise], block_size=1152)) <= DEFAULT.body_max_bytes - 8192   # e sobra para os metadados


def test_corpo_sem_tamanho_nao_passa(client):
    response = client.post("/v1/transcribe", content=iter([fixture(SILENCE)]),
                           headers={"content-type": "audio/flac", "x-fake-transcript": script_header()})
    assert response.status_code == 413


def test_corpo_vazio_nao_e_flac(client):
    response = post(client, b"")
    assert response.status_code == 422 and response.json() == {"error": "invalid_audio", "reason": "not_flac"}


def test_duracao_no_limite_passa_e_acima_nao(client):
    assert post(client, fixture("silence-60000ms.flac")).status_code == 200
    response = post(client, fixture("silence-60001ms.flac"))
    assert response.status_code == 422
    assert response.json() == {"error": "audio_too_long", "duration_ms": 60001, "max_duration_ms": 60000}


def test_limite_vem_da_variavel_e_o_corpo_sai_dele(monkeypatch):
    monkeypatch.setenv("SPEECH_MAX_DURATION_MS", "2000")
    with running(limits=None) as c:
        limits = c.app.state.limits
        assert limits == Limits(2000) and limits.body_max_bytes == 2000 * 34 + 65_536
        assert c.get("/v1/health").json()["limits"] == {"max_duration_ms": 2000, "body_max_bytes": limits.body_max_bytes}
        assert post(c, fixture(SILENCE)).status_code == 200
        assert post(c, fixture("silence-60000ms.flac")).json()["max_duration_ms"] == 2000
        assert post(c, at_body_limit(limits)).status_code == 200
        assert post(c, b"x" * (limits.body_max_bytes + 1)).status_code == 413


def test_variavel_vazia_vale_o_padrao(monkeypatch):
    monkeypatch.setenv("SPEECH_MAX_DURATION_MS", " ")
    assert Limits.from_env(os.environ) == DEFAULT


@pytest.mark.parametrize("value", ["abc", "0", "-5", "1.5", "6e4", "60 s", "١٠"])
def test_limite_invalido_impede_a_subida_e_diz_o_que_fazer(value):
    with pytest.raises(ConfigError) as error:
        Limits.from_env({"SPEECH_MAX_DURATION_MS": value})
    message = str(error.value)
    assert f"SPEECH_MAX_DURATION_MS={value!r}" in message and "apague a variável" in message and "padrão, 60000" in message


@pytest.mark.parametrize("value, message", [
    (None, "SPEECH_ENGINE não foi definida"), ("", "SPEECH_ENGINE não foi definida"),
    ("whisper", "SPEECH_ENGINE='whisper' não é um motor desta instalação"),
])
def test_motor_ausente_ou_desconhecido_impede_a_subida(value, message):
    env = {} if value is None else {"SPEECH_ENGINE": value}
    with pytest.raises(ConfigError) as error:
        engine_from_env(env)
    assert message in str(error.value) and "scripted" in str(error.value)


def test_motor_que_nao_esta_na_instalacao(monkeypatch):
    """Na imagem da fatia 3, o scripted fica de fora: pedir por ele não sobe."""
    monkeypatch.setitem(engines.ENGINES, "scripted", "fluency.speech.engines.nao_existe")
    with pytest.raises(ConfigError, match="não é um motor desta instalação"):
        engine_from_env({"SPEECH_ENGINE": "scripted"})


def _free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def _env(**extra):
    env = {k: v for k, v in os.environ.items() if not k.startswith("SPEECH_")}
    return env | {"PYTHONPATH": str(ROOT / "python"), "PYTHONDONTWRITEBYTECODE": "1"} | extra


@pytest.mark.parametrize("extra, message", [
    ({}, "SPEECH_ENGINE não foi definida"),
    ({"SPEECH_ENGINE": "scripted", "SPEECH_MAX_DURATION_MS": "mil"}, "SPEECH_MAX_DURATION_MS='mil'"),
])
def test_uvicorn_nao_sobe_com_configuracao_invalida(extra, message):
    """No processo de verdade: sai na importação do app, com a mensagem e sem traceback."""
    command = [sys.executable, "-m", "uvicorn", "fluency.services.speech:app", "--host", "127.0.0.1", "--port", str(_free_port())]
    result = subprocess.run(command, capture_output=True, text=True, env=_env(**extra), cwd=ROOT, timeout=60)
    assert result.returncode != 0
    assert "O Speech não sobe" in result.stderr and message in result.stderr
    assert "Traceback" not in result.stderr


def test_importar_o_modulo_nao_exige_o_motor():
    code = "import fluency.services.speech as s; print(hasattr(s, 'create_app'))"
    result = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, env=_env(), cwd=ROOT)
    assert result.returncode == 0 and result.stdout.strip() == "True", result.stderr


# Tipo do conteúdo


@pytest.mark.parametrize("content_type", ["audio/flac", "AUDIO/FLAC", "audio/flac; codecs=flac", " audio/flac "])
def test_audio_flac_passa(client, content_type):
    assert post(client, fixture(SILENCE), content_type=content_type).status_code == 200


@pytest.mark.parametrize("content_type", ["audio/wav", "audio/x-flac", "application/octet-stream", "application/json", ""])
def test_outro_tipo_da_415(client, content_type):
    response = post(client, fixture(SILENCE), content_type=content_type)
    assert response.status_code == 415
    assert response.json() == {"error": "unsupported_media_type", "expected": "audio/flac"}


def test_multipart_da_415(client):
    response = client.post("/v1/transcribe", files={"audio": ("a.flac", fixture(SILENCE), "audio/flac")},
                           headers={"x-fake-transcript": script_header()})
    assert response.status_code == 415


# O roteiro do motor falso


def test_cabecalho_com_e_sem_o_igual_do_fim(client):
    header = script_header("Hi there.", "Hi there!")
    assert len(header) % 4   # este precisa de "="
    padded = header + "=" * (-len(header) % 4)
    for value in (header, padded):
        body = post(client, fixture(SILENCE), header=value).json()
        assert (body["display"]["text"], body["proof"]["text"]) == ("Hi there.", "Hi there!")


def test_ordem_das_chaves_nao_importa(client):
    header = encode_script({"proof": "B.", "display": "A."})
    body = post(client, fixture(SILENCE), header=header).json()
    assert (body["display"]["text"], body["proof"]["text"]) == ("A.", "B.")


@pytest.mark.parametrize("header, reason", [
    (False, "missing"),
    ("a b", "not_base64url"), ("abc+/", "not_base64url"), ("abcde", "not_base64url"), ("ab=c", "not_base64url"),
    (base64.urlsafe_b64encode(b"{display").decode(), "not_json"),
    (base64.urlsafe_b64encode(b"\xff\xfe").decode(), "not_json"),
    (encode_script(["a", "b"]), "fields"),
    (encode_script({"display": "a"}), "fields"),
    (encode_script({"display": "a", "proof": "b", "item_id": "W01-001"}), "fields"),
    (encode_script({"display": "a", "proof": None}), "fields"),
    (encode_script({"display": "a", "proof": ["b"]}), "fields"),
])
def test_roteiro_invalido(client, header, reason):
    response = post(client, fixture(SILENCE), header=header)
    assert response.status_code == 422
    assert response.json() == {"error": "invalid_fake_transcript", "reason": reason}


def test_roteiro_e_conferido_antes_do_audio(client):
    assert post(client, b"nada", header=False).json()["error"] == "invalid_fake_transcript"


# Estados do motor


def test_carregando_ate_o_motor_ficar_pronto():
    gate = threading.Event()

    def slow(name):
        assert gate.wait(30)
        from fluency.speech.engines import load

        return load(name)

    with running(loader=slow, wait=False) as c:
        health = c.get("/v1/health")
        assert health.status_code == 503 and health.json()["status"] == "loading"
        assert post(c, fixture(SILENCE)).json() == {"error": "loading"}
        gate.set()
        assert c.app.state.service.settled.wait(10)
        assert c.get("/v1/health").status_code == 200
        assert post(c, fixture(SILENCE)).status_code == 200


def test_saude_com_o_motor_pronto(client):
    body = client.get("/v1/health").json()
    assert body["status"] == "ok" and body["origin"] == "fake"
    assert body["speech_code_sha256"] == speech_code_digest()
    assert body["limits"] == DEFAULT.as_dict()


def test_indisponivel_diz_o_motivo_e_nao_transcreve():
    with running(loader=failing_loader) as c:
        health = c.get("/v1/health")
        assert health.status_code == 503 and health.json()["status"] == "unavailable"
        assert "OSError" in health.json()["problems"][0]
        response = post(c, fixture(SILENCE))
        assert response.status_code == 503 and response.json()["error"] == "unavailable"


def test_motor_que_falha_da_500_sem_a_mensagem():
    with running(loader=loader_of(FailingEngine())) as c:
        response = post(c, fixture(SILENCE))
    assert response.status_code == 500 and response.json() == {"error": "transcription_failed"}
    assert SENTINEL not in response.text


def test_palavras_fora_da_regra_dao_500():
    with running(loader=loader_of(WordsEngine([Word("I", 0, 300), Word("am", 200, 400)]))) as c:
        assert post(c, fixture(SILENCE)).status_code == 500


def test_fim_da_ultima_palavra_e_cortado_na_duracao():
    with running(loader=loader_of(WordsEngine([Word("I", 0, 1000), Word("am.", 1000, 1580)]))) as c:
        body = post(c, fixture(SILENCE)).json()
    for role in ("display", "proof"):
        assert body[role]["words"][-1] == {"word": "am.", "start_ms": 1000, "end_ms": 1500}
        assert body[role]["text"] == "I am."


def test_sem_documentacao_automatica(client):
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 404


# Uma transcrição por vez


def test_lock_deixa_uma_transcricao_por_vez():
    engine = SlowEngine(0.05)
    responses = []
    with running(loader=loader_of(engine)) as c:
        threads = [threading.Thread(target=lambda: responses.append(post(c, fixture(SILENCE)))) for _ in range(4)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join(30)
    assert [r.status_code for r in responses] == [200] * 4
    assert engine.peak == 1
    # Houve disputa de verdade: alguém esperou a vez de outro (2 papéis × 50 ms).
    assert max(r.json()["timing_ms"]["queue"] for r in responses) >= 80


def test_erro_de_audio_nao_espera_o_lock():
    engine = SlowEngine(0.5)
    with running(loader=loader_of(engine)) as c:
        busy = threading.Thread(target=lambda: post(c, fixture(SILENCE)))
        busy.start()
        time.sleep(0.1)
        start = time.perf_counter()
        assert post(c, fixture("silence-500ms-stereo.flac")).status_code == 422
        assert time.perf_counter() - start < 0.4
        busy.join(30)


# O que não fica registrado


def _flac_with_sentinel():
    return fw.encode([fw.sine(500)], comments=[f"TITLE={SENTINEL}"])


def test_nada_da_fala_vai_para_o_log(caplog):
    header = script_header(f"I said {SENTINEL}.", SENTINEL)
    with caplog.at_level(logging.DEBUG):
        with running() as c:
            ok = post(c, _flac_with_sentinel(), header=header)
            assert ok.status_code == 200 and SENTINEL in ok.json()["display"]["text"]
            bad_script = base64.urlsafe_b64encode(f'{{"display": "{SENTINEL}'.encode()).decode()
            errors = [
                post(c, _flac_with_sentinel(), header=bad_script),
                post(c, _flac_with_sentinel()[:-300], header=header),
                post(c, b"fLaC" + SENTINEL.encode(), header=header),
                post(c, SENTINEL.encode(), header=header, content_type="text/plain"),
            ]
        with running(loader=loader_of(FailingEngine())) as c:
            errors.append(post(c, _flac_with_sentinel(), header=header))
        with running(loader=loader_of(WordsEngine([Word(SENTINEL, 0, 300), Word(SENTINEL, 200, 400)]))) as c:
            errors.append(post(c, _flac_with_sentinel(), header=header))
    assert [r.status_code for r in errors] == [422, 422, 422, 415, 500, 500]
    assert all(SENTINEL not in r.text and header not in r.text for r in errors)
    assert "a transcrição falhou: display: RuntimeError" in caplog.text
    assert SENTINEL not in caplog.text and header not in caplog.text


def test_uvicorn_em_nivel_trace_nao_grava_a_fala(tmp_path):
    """No processo de verdade: o nível mais falador do uvicorn, com o log de acesso, com sucesso e com erro."""
    port = _free_port()
    output = tmp_path / "uvicorn.log"
    command = [sys.executable, "-m", "uvicorn", "fluency.services.speech:app", "--host", "127.0.0.1", "--port", str(port),
               "--log-level", "trace"]
    header = script_header(f"I said {SENTINEL}.", SENTINEL)
    with open(output, "w", encoding="utf-8") as log_file:
        process = subprocess.Popen(command, stdout=log_file, stderr=subprocess.STDOUT, env=_env(SPEECH_ENGINE="scripted"), cwd=ROOT)
    url = f"http://127.0.0.1:{port}"
    try:
        for _ in range(100):
            try:
                if httpx.get(f"{url}/v1/health", trust_env=False).status_code == 200:
                    break
            except httpx.TransportError:
                pass
            time.sleep(0.1)
        else:
            pytest.fail(output.read_text(encoding="utf-8"))
        with httpx.Client(base_url=url, trust_env=False) as c:
            headers = {"content-type": "audio/flac", "x-fake-transcript": header}
            assert c.post("/v1/transcribe", content=_flac_with_sentinel(), headers=headers).status_code == 200
            assert c.post("/v1/transcribe", content=_flac_with_sentinel()[:-300], headers=headers).status_code == 422
            bad = {"content-type": "audio/flac", "x-fake-transcript": SENTINEL}
            assert c.post("/v1/transcribe", content=_flac_with_sentinel(), headers=bad).status_code == 422
    finally:
        process.terminate()
        process.wait(10)
    text = output.read_text(encoding="utf-8")
    assert "POST /v1/transcribe" in text
    assert SENTINEL not in text and header not in text


def test_servico_nao_abre_arquivo_ao_transcrever():
    """Confere com um audit hook: depois de subir, o áudio não vai para arquivo nenhum, nem temporário. Só código é
    aberto, se algum módulo for importado na primeira chamada."""
    code = f"""
import json, os, sys
os.environ["SPEECH_ENGINE"] = "scripted"
sys.path.insert(0, {str(ROOT / "python/tests")!r})
import flac_writer as fw
from fastapi.testclient import TestClient
from fluency.services.speech import app
body = fw.encode([fw.sine(500)])
opened = []
with TestClient(app) as client:
    assert app.state.service.settled.wait(10)
    sys.addaudithook(lambda event, args: opened.append(str(args[0])) if event == "open" else None)
    headers = {{"content-type": "audio/flac", "x-fake-transcript": {script_header()!r}}}
    assert client.post("/v1/transcribe", content=body, headers=headers).status_code == 200
    assert client.post("/v1/transcribe", content=body[:-300], headers=headers).status_code == 422
    assert client.post("/v1/transcribe", content=body, headers=headers).status_code == 200
print(json.dumps(opened))
"""
    result = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, cwd=ROOT,
                            env=_env())
    assert result.returncode == 0, result.stderr
    opened = json.loads(result.stdout.splitlines()[-1])
    assert [p for p in opened if not p.endswith((".py", ".pyc", ".so"))] == []
