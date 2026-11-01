"""O serviço HTTP de julgamento, de verdade, com o TestClient do FastAPI, sobre um pacote gerado pelo make_pack."""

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
from fastapi.testclient import TestClient

from conftest import ROOT, clone_pack, point_current
from fluency.content.make_pack import judge_code_digest
from fluency.services import judge as service_module
from fluency.services.judge import ANSWER_MAX_CHARS, BODY_MAX_BYTES, WORD_MAX_CHARS, create_app

V1, V2 = "2026.01.01-1", "2026.01.01-2"
SENTINEL = "Xylophone-sentinel-answer"
ITEMS = "content/packs/week-01/items.jsonl"


def accept_banana(folder):
    path = folder / ITEMS
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
    next(r for r in rows if r["id"] == "W01-001")["accepted"].append("Banana.")
    path.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n", encoding="utf-8")


def corrupt(folder):
    path = folder / "content/frames/slots.json"
    path.write_text(path.read_text(encoding="utf-8") + " ", encoding="utf-8")


@pytest.fixture
def packs(built_pack, tmp_path):
    folder = tmp_path / "packs"
    folder.mkdir()
    clone_pack(built_pack[1], folder, V1)
    clone_pack(built_pack[1], folder, V2, accept_banana)
    point_current(folder, V1)
    return folder


@pytest.fixture
def client(packs):
    with TestClient(create_app(packs / "current")) as c:
        yield c


def judge(client, item_id="W01-001", answer="I need to sleep."):
    return client.post("/v1/judge", json={"item_id": item_id, "answer": answer})


# /v1/judge


@pytest.mark.parametrize("item_id, answer, result, review", [
    ("W01-001", "I need to sleep.", "certo", []),
    ("W01-026", "She works at home.", "certo", []),
    ("W01-051", "I'm a backend developer.", "certo", ["lacuna_aberta"]),
    ("W01-078", "Just to clarify, the deadline is Friday.", "certo", ["reticencias"]),
    ("W01-001", "", "nao_reconhecido", ["nao_reconhecido"]),
    ("W01-026", "Banana.", "errado", []),
])
def test_julga_e_diz_a_versao(client, item_id, answer, result, review):
    response = judge(client, item_id, answer)
    assert response.status_code == 200
    assert response.json() == {"pack_version": V1, "result": result, "hits": [], "review": review}


def test_achados_vem_com_a_regra(client):
    body = judge(client, "W01-026", "She work at home.").json()
    assert body["result"] == "errado"
    assert body["hits"] == [{"linter": "LN-3S-MISSING", "rule_id": "R-PS-3S", "type": "agreement", "span": "She work", "start": 0, "end": 8}]


def test_item_desconhecido_da_404_com_a_versao(client):
    response = judge(client, "W99-999")
    assert response.status_code == 404
    assert response.json() == {"pack_version": V1, "error": "unknown_item"}


# O que não passa


def test_no_limite_passa_e_acima_nao(client):
    at_limit = ("a " * ANSWER_MAX_CHARS)[:ANSWER_MAX_CHARS]
    assert judge(client, answer=at_limit).status_code == 200
    response = judge(client, answer=at_limit + "a")
    assert response.status_code == 422
    assert response.json()["detail"][0]["type"] == "string_too_long"


@pytest.mark.parametrize("extra", [{"audio": "UklGRg=="}, {"answer_audio": "x"}, {"base64": "x"}])
def test_campo_a_mais_nao_passa(client, extra):
    response = client.post("/v1/judge", json={"item_id": "W01-001", "answer": "I need to sleep.", **extra})
    assert response.status_code == 422
    assert response.json()["detail"][0]["type"] == "extra_forbidden"


@pytest.mark.parametrize("body", [
    {"item_id": "W01-001"}, {"answer": "x"}, {}, {"item_id": "W01-001", "answer": 1}, {"item_id": "W01-001", "answer": None},
    {"item_id": 1, "answer": "x"}, {"item_id": "", "answer": "x"}, {"item_id": "W" * 65, "answer": "x"}, {"item_id": "W01-001", "answer": ["x"]},
])
def test_pedido_malformado_nao_passa(client, body):
    assert client.post("/v1/judge", json=body).status_code == 422


def test_audio_em_base64_nao_passa(client):
    short = "UklGRiQAAABXQVZF" * 5
    assert len(short) > WORD_MAX_CHARS
    response = judge(client, answer=short)
    assert response.status_code == 422
    assert response.json()["detail"][0]["type"] == "value_error"
    assert judge(client, answer="data:audio/wav;base64," + short).status_code == 422
    assert judge(client, answer=short * 100).status_code == 413   # grande demais: nem chega a ser lido


def test_palavra_no_limite_passa(client):
    assert judge(client, answer="a" * WORD_MAX_CHARS).status_code == 200


def test_corpo_grande_nem_e_lido(client):
    response = client.post("/v1/judge", content=b"x" * (BODY_MAX_BYTES + 1), headers={"content-type": "application/json"})
    assert response.status_code == 413
    assert response.json() == {"pack_version": V1, "error": "body_too_large"}


def test_corpo_sem_tamanho_nao_passa(client):
    response = client.post("/v1/judge", content=iter([b"{}"]), headers={"content-type": "application/json"})
    assert response.status_code == 413


def test_o_maior_json_valido_cabe_no_corpo(client):
    answer = "é" * (ANSWER_MAX_CHARS - 1)
    words = " ".join(answer[i:i + WORD_MAX_CHARS] for i in range(0, 900, WORD_MAX_CHARS))
    body = json.dumps({"item_id": "W01-001", "answer": words}, ensure_ascii=True).encode()
    assert len(body) <= BODY_MAX_BYTES
    assert client.post("/v1/judge", content=body, headers={"content-type": "application/json"}).status_code == 200


def test_arquivo_de_audio_nao_passa(client):
    response = client.post("/v1/judge", files={"audio": ("a.wav", b"RIFF....WAVE", "audio/wav")})
    assert response.status_code == 422


def test_erro_de_validacao_nao_devolve_a_resposta(client):
    response = client.post("/v1/judge", json={"item_id": "W01-001", "answer": SENTINEL * 100, "x": SENTINEL})
    assert response.status_code == 422
    assert SENTINEL not in response.text.replace('"x"', "")


def test_json_quebrado_nao_passa_nem_ecoa(client):
    response = client.post("/v1/judge", content=b'{"answer": "' + SENTINEL.encode(), headers={"content-type": "application/json"})
    assert response.status_code == 422
    assert SENTINEL not in response.text


def test_sem_documentacao_automatica(client):
    for path in ("/docs", "/redoc", "/openapi.json"):
        assert client.get(path).status_code == 404


# Pior caso do tempo


@pytest.mark.parametrize("answer", [
    ("At the moment, I'm currently an on at in at the a the and team the the a in m x at team the an team with now in in x " * 9)[:ANSWER_MAX_CHARS],
    ("a " * ANSWER_MAX_CHARS)[:ANSWER_MAX_CHARS],
    ("Did you saw my email " * 50)[:ANSWER_MAX_CHARS],
    ("x" * WORD_MAX_CHARS + " ") * 15,
    ("um, " * ANSWER_MAX_CHARS)[:ANSWER_MAX_CHARS],
])
@pytest.mark.parametrize("item_id", ["W01-069", "W01-070", "W01-001"])
def test_pior_caso_no_limite_fica_longe_de_travar(client, item_id, answer):
    """Medido: 25 ms no pior caso. O teto é folgado de propósito, para pegar explosão, e não variação da máquina."""
    start = time.perf_counter()
    assert judge(client, item_id, answer).status_code == 200
    assert time.perf_counter() - start < 1


# /v1/health


def test_saude_com_pacote(client):
    response = client.get("/v1/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "pack_version": V1, "judge_code_sha256": judge_code_digest()}


# Subida sem pacote válido


@pytest.mark.parametrize("break_it", ["ausente", "alterado", "outro_codigo"])
def test_sobe_em_503_dizendo_o_motivo_e_nao_julga(packs, break_it):
    if break_it == "ausente":
        (packs / "current").unlink()
    elif break_it == "alterado":
        corrupt(packs / V1)
    else:
        path = packs / V1 / "manifest.json"
        path.write_text(path.read_text(encoding="utf-8").replace(judge_code_digest(), "0" * 64), encoding="utf-8")
    with TestClient(create_app(packs / "current")) as c:
        health = c.get("/v1/health")
        assert health.status_code == 503
        body = health.json()
        assert body["status"] == "unavailable" and body["pack_version"] is None and body["problems"]
        assert body["judge_code_sha256"] == judge_code_digest()
        verdict = judge(c)
        assert verdict.status_code == 503
        assert verdict.json()["pack_version"] is None and verdict.json()["error"] == "no_pack" and verdict.json()["problems"]
        assert "result" not in verdict.json()


def test_molde_quebrado_com_manifesto_certo_fica_em_503(built_pack, tmp_path):
    def broken(folder):
        path = folder / ITEMS
        rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
        next(r for r in rows if r["id"] == "W01-051")["frames"].append("I am {NOPE}.")
        path.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n", encoding="utf-8")

    clone_pack(built_pack[1], tmp_path, V1, broken)
    with TestClient(create_app(tmp_path / V1)) as c:
        assert c.get("/v1/health").status_code == 503
        assert "NOPE" in c.get("/v1/health").json()["problems"][0]


def test_lacuna_circular_nao_derruba_o_servico(built_pack, tmp_path):
    def circular(folder):
        path = folder / "content/frames/slots.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        data["slots"]["CITY"] = ["{CITY}"]
        path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    clone_pack(built_pack[1], tmp_path, V1, circular)
    with TestClient(create_app(tmp_path / V1)) as c:
        assert c.get("/v1/health").status_code == 503
        assert "lacuna circular" in c.get("/v1/health").json()["problems"][0]


def test_reload_sai_do_503_quando_o_pacote_fica_bom(packs):
    target = packs / "current"
    target.unlink()
    with TestClient(create_app(target)) as c:
        assert c.get("/v1/health").status_code == 503
        point_current(packs, V1)
        assert c.post("/v1/reload").status_code == 200
        assert c.get("/v1/health").json()["pack_version"] == V1
        assert judge(c).json()["result"] == "certo"


def test_variavel_e_padrao_do_caminho(monkeypatch, packs):
    monkeypatch.setenv("JUDGE_PACK", str(packs / "current"))
    assert create_app().state.service.pack_dir == packs / "current"
    monkeypatch.delenv("JUDGE_PACK")
    assert create_app().state.service.pack_dir == ROOT / "tmp/packs/current"
    monkeypatch.setenv("JUDGE_PACK", "")
    assert create_app().state.service.pack_dir == ROOT / "tmp/packs/current"


# /v1/reload


def test_reload_bom_troca_de_versao(client, packs):
    assert judge(client, answer="Banana.").json()["result"] == "nao_reconhecido"
    point_current(packs, V2)
    assert judge(client, answer="Banana.").json()["pack_version"] == V1   # só troca com o reload
    response = client.post("/v1/reload")
    assert response.status_code == 200
    assert response.json() == {"status": "ok", "pack_version": V2, "judge_code_sha256": judge_code_digest()}
    assert judge(client, answer="Banana.").json() == {"pack_version": V2, "result": "certo", "hits": [], "review": []}


def test_reload_do_mesmo_pacote_nao_muda_nada(client):
    before = client.get("/v1/health").json()
    assert client.post("/v1/reload").json() == before
    assert client.get("/v1/health").json() == before


@pytest.mark.parametrize("break_it, message", [
    (corrupt, "alterado: content/frames/slots.json"),
    (lambda f: (f / "content/extra.json").write_text("{}"), "fora do manifesto"),
    (lambda f: (f / "manifest.json").write_text("{"), "ilegível"),
    (lambda f: (f / "content/link").symlink_to("../manifest.json"), "link simbólico"),
])
def test_reload_ruim_mantem_o_carregado_e_da_409(client, packs, break_it, message):
    break_it(packs / V2)
    point_current(packs, V2)
    response = client.post("/v1/reload")
    assert response.status_code == 409
    body = response.json()
    assert body["status"] == "rejected" and body["pack_version"] == V1
    assert any(message in p for p in body["problems"])
    assert client.get("/v1/health").json()["pack_version"] == V1
    assert judge(client).json() == {"pack_version": V1, "result": "certo", "hits": [], "review": []}


def test_reload_confere_o_codigo_do_julgamento(client, packs):
    path = packs / V2 / "manifest.json"
    path.write_text(path.read_text(encoding="utf-8").replace(judge_code_digest(), "0" * 64), encoding="utf-8")
    point_current(packs, V2)
    response = client.post("/v1/reload")
    assert response.status_code == 409
    assert any("judge_code_sha256" in p for p in response.json()["problems"])


def test_codigo_novo_em_disco_com_processo_antigo_nao_troca(client, packs):
    """verify_pack lê o código do disco; o processo em execução pode ser anterior a ele."""
    client.app.state.service.code_sha256 = "0" * 64
    point_current(packs, V2)
    response = client.post("/v1/reload")
    assert response.status_code == 409 and "reinicie" in response.json()["problems"][0]
    assert judge(client).json()["pack_version"] == V1


def test_erro_inesperado_na_leitura_vira_409(client, packs, monkeypatch):
    def boom(_folder):
        raise RuntimeError("falhou")

    monkeypatch.setattr(service_module, "Pack", boom)
    point_current(packs, V2)
    response = client.post("/v1/reload")
    assert response.status_code == 409 and "falhou" in response.json()["problems"][0]
    assert judge(client).json()["pack_version"] == V1


# Troca atômica


def test_quem_julga_durante_a_leitura_fica_com_o_pacote_velho(client, packs, monkeypatch):
    reading, release = threading.Event(), threading.Event()
    real = service_module.Pack

    def slow(folder):
        reading.set()
        assert release.wait(30)
        return real(folder)

    monkeypatch.setattr(service_module, "Pack", slow)
    point_current(packs, V2)
    result = {}
    thread = threading.Thread(target=lambda: result.update(response=client.post("/v1/reload")))
    thread.start()
    assert reading.wait(30)
    assert judge(client, answer="Banana.").json()["pack_version"] == V1
    assert client.get("/v1/health").json()["pack_version"] == V1
    release.set()
    thread.join(30)
    assert result["response"].status_code == 200
    assert judge(client, answer="Banana.").json() == {"pack_version": V2, "result": "certo", "hits": [], "review": []}


def test_verify_e_leitura_veem_a_mesma_versao(client, packs, monkeypatch):
    """current muda entre a conferência e a leitura: fica na versão conferida, sem misturar."""
    real = service_module.verify_pack

    def swap_after(folder):
        problems = real(folder)
        point_current(packs, V2)
        return problems

    monkeypatch.setattr(service_module, "verify_pack", swap_after)
    assert client.post("/v1/reload").json()["pack_version"] == V1
    assert judge(client, answer="Banana.").json()["result"] == "nao_reconhecido"


def test_cada_resposta_sai_inteira_de_um_pacote(client, packs):
    """Com o reload trocando sem parar: a versão da resposta sempre casa com o que aquela versão julga."""
    stop = threading.Event()
    seen, wrong, failures = set(), [], []

    def judging():
        while not stop.is_set():
            response = judge(client, answer="Banana.")
            if response.status_code != 200:
                failures.append(response.status_code)
                continue
            body = response.json()
            seen.add(body["pack_version"])
            expected = "certo" if body["pack_version"] == V2 else "nao_reconhecido"
            if body["result"] != expected:
                wrong.append(body)

    threads = [threading.Thread(target=judging) for _ in range(4)]
    for thread in threads:
        thread.start()
    try:
        for version in (V2, V1, V2, V1, V2, V1):
            point_current(packs, version)
            assert client.post("/v1/reload").status_code == 200
    finally:
        stop.set()
        for thread in threads:
            thread.join(30)
    assert not wrong and not failures
    assert seen == {V1, V2}


# O que não fica registrado


def test_a_resposta_nao_vai_para_o_log(client, caplog):
    with caplog.at_level(logging.DEBUG):
        assert judge(client, answer=f"I need to sleep {SENTINEL}.").status_code == 200
        assert judge(client, "W99-999", SENTINEL).status_code == 404
        assert client.post("/v1/judge", json={"answer": SENTINEL, "x": 1}).status_code == 422
    assert SENTINEL not in caplog.text


def _free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def test_uvicorn_em_nivel_trace_nao_grava_a_resposta(built_pack, tmp_path):
    """No processo de verdade: o nível mais falador do uvicorn, com sucesso e com erro."""
    port = _free_port()
    output = tmp_path / "uvicorn.log"
    env = os.environ | {"PYTHONPATH": str(ROOT / "python"), "JUDGE_PACK": str(built_pack[1]), "PYTHONDONTWRITEBYTECODE": "1"}
    command = [sys.executable, "-m", "uvicorn", "fluency.services.judge:app", "--host", "127.0.0.1", "--port", str(port), "--log-level", "trace"]
    with open(output, "w", encoding="utf-8") as log_file:
        process = subprocess.Popen(command, stdout=log_file, stderr=subprocess.STDOUT, env=env, cwd=ROOT)
    url = f"http://127.0.0.1:{port}"
    try:
        for _ in range(100):
            try:
                if httpx.get(f"{url}/v1/health", trust_env=False).status_code == 200:
                    break
            except httpx.TransportError:
                time.sleep(0.1)
        else:
            pytest.fail(output.read_text(encoding="utf-8"))
        with httpx.Client(base_url=url, trust_env=False) as c:
            assert c.post("/v1/judge", json={"item_id": "W01-001", "answer": SENTINEL}).status_code == 200
            assert c.post("/v1/judge", json={"item_id": "W99-999", "answer": SENTINEL}).status_code == 404
            assert c.post("/v1/judge", json={"answer": SENTINEL, "extra": SENTINEL}).status_code == 422
    finally:
        process.terminate()
        process.wait(10)
    text = output.read_text(encoding="utf-8")
    assert "POST /v1/judge" in text
    assert SENTINEL not in text


def test_servico_so_abre_o_pacote(built_pack):
    """Confere com um audit hook o que o processo abre de fato: nada de storage/, data/ ou áudio."""
    pack = built_pack[1].resolve()
    code = f"""
import json, os, sys
os.environ["JUDGE_PACK"] = {str(pack)!r}
opened = []
sys.addaudithook(lambda event, args: opened.append(str(args[0])) if event == "open" else None)
from fastapi.testclient import TestClient
from fluency.services.judge import app
with TestClient(app) as client:
    assert client.get("/v1/health").status_code == 200
    assert client.post("/v1/judge", json=dict(item_id="W01-001", answer="I need to sleep.")).status_code == 200
    assert client.post("/v1/reload").status_code == 200
print(json.dumps(opened))
"""
    result = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, cwd=ROOT,
                            env=os.environ | {"PYTHONPATH": str(ROOT / "python")})
    assert result.returncode == 0, result.stderr
    opened = [p for p in json.loads(result.stdout.splitlines()[-1]) if str(ROOT) in p and "/python/" not in p]
    assert opened
    for path in opened:
        assert path.startswith(str(pack) + "/"), path
