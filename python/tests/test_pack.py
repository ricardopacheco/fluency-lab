"""Um pacote carregado de uma pasta: sem estado global, com as próprias lacunas, regras fixas e cache."""

import json
import subprocess
import sys

import pytest

from conftest import ROOT, clone_pack, point_current, run_module
from fluency.judge import frames as frames_module
from fluency.judge.frames import Frames, default_frames
from fluency.judge.pack import Pack, PackError

SLOTS = "content/frames/slots.json"
ITEMS = "content/packs/week-01/items.jsonl"
LINTERS = "content/linters/linters.json"


def edit_json(path, change):
    data = json.loads(path.read_text(encoding="utf-8"))
    change(data)
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")


def edit_item(folder, item_id, change):
    path = folder / ITEMS
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
    for row in rows:
        if row["id"] == item_id:
            change(row)
    path.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n", encoding="utf-8")


@pytest.fixture
def source(built_pack):
    return built_pack[1]


def test_le_a_versao_e_julga(source):
    pack = Pack(source)
    assert pack.version == source.resolve().name
    assert len(pack.items) == 100
    assert pack.judge("W01-001", "I need to sleep.")["result"] == "certo"
    with pytest.raises(KeyError):
        pack.judge("W99-999", "x")


def test_dois_pacotes_com_lacunas_e_regras_proprias(source, tmp_path):
    def other(folder):
        edit_json(folder / SLOTS, lambda d: d["slots"]["CITY"].append("xanadu"))
        edit_json(folder / LINTERS, lambda d: d.update(linters=[r for r in d["linters"] if r["id"] != "LN-3S-MISSING"]))

    a, b = Pack(source), Pack(clone_pack(source, tmp_path, "2026.01.01-2", other))
    assert a.frames is not b.frames
    assert not a.frames.matches("I live in {CITY}.", "I live in Xanadu.")
    assert b.frames.matches("I live in {CITY}.", "I live in Xanadu.")
    assert a.judge("W01-001", "He work from home.")["result"] == "errado"
    assert b.judge("W01-001", "He work from home.")["result"] == "nao_reconhecido"


def test_pacotes_nao_mexem_no_padrao_dos_scripts(source, tmp_path):
    before = default_frames().slots["CITY"]
    Pack(clone_pack(source, tmp_path, "2026.01.01-2", lambda f: edit_json(f / SLOTS, lambda d: d["slots"]["CITY"].append("xanadu"))))
    assert default_frames().slots["CITY"] == before and "xanadu" not in before


def test_cada_frames_tem_o_proprio_cache():
    a, b = Frames(ROOT / "data" / SLOTS), Frames(ROOT / "data" / SLOTS)
    a.compile("I live in {CITY}.")
    assert b._compiled == {}
    assert len(a._compiled) == 1


def test_a_pasta_e_resolvida_uma_vez(source, tmp_path):
    """current muda durante a leitura: o pacote fica inteiro na versão que abriu."""
    packs = tmp_path / "packs"
    packs.mkdir()
    clone_pack(source, packs, "2026.01.01-1")
    clone_pack(source, packs, "2026.01.01-2", lambda f: edit_item(f, "W01-001", lambda i: i["accepted"].append("Banana.")))
    current = point_current(packs, "2026.01.01-1")
    original = Frames.__init__

    def swap_then_read(self, slots_file):
        point_current(packs, "2026.01.01-2")
        original(self, slots_file)

    Frames.__init__ = swap_then_read
    try:
        pack = Pack(current)
    finally:
        Frames.__init__ = original
    assert current.resolve().name == "2026.01.01-2"
    assert pack.version == "2026.01.01-1"
    assert pack.judge("W01-001", "Banana.")["result"] == "nao_reconhecido"


@pytest.mark.parametrize("break_it, message", [
    (lambda f: edit_item(f, "W01-001", lambda i: i.update(status="draft")), "W01-001"),
    (lambda f: edit_item(f, "W01-001", lambda i: i.update(type="outro")), "tipo desconhecido"),
    (lambda f: edit_item(f, "W01-001", lambda i: i.update(accepted=[])), "sem formas"),
    (lambda f: edit_item(f, "W01-051", lambda i: i.update(frames=[])), "sem formas"),
    (lambda f: edit_item(f, "W01-002", lambda i: i.update(id="W01-001")), "duas vezes"),
    (lambda f: (f / ITEMS).unlink(), "nenhuma lição"),
])
def test_pacote_que_nao_serve_para_julgar_e_recusado(source, tmp_path, break_it, message):
    with pytest.raises(PackError, match=message):
        Pack(clone_pack(source, tmp_path, "2026.01.01-2", break_it))


def test_molde_quebrado_recusa_na_carga(source, tmp_path):
    folder = clone_pack(source, tmp_path, "2026.01.01-2", lambda f: edit_item(f, "W01-051", lambda i: i["frames"].append("I am {NOPE}.")))
    with pytest.raises(KeyError):
        Pack(folder)


def test_sem_cmudict_recusa_na_carga(source, tmp_path):
    folder = clone_pack(source, tmp_path, "2026.01.01-2", lambda f: (f / "cmudict/cmudict.dict").unlink())
    with pytest.raises(FileNotFoundError, match="LN-A-AN"):
        Pack(folder)


# A API que os scripts usam continua, e importar não lê dados


def test_api_dos_scripts_continua():
    assert frames_module.SLOTS is default_frames().slots
    assert frames_module.CLOSED_SLOTS is default_frames().closed_slots
    assert frames_module.compile_frame("I live in {CITY}.") is frames_module.compile_frame("I live in {CITY}.")
    assert frames_module.matches("I live in {CITY}.", "I live in Campinas.")
    assert not frames_module.matches("I work at {ORG_NAME}.", "I work at Nubank.", closed=True)
    with pytest.raises(AttributeError):
        frames_module.NAO_EXISTE


def test_testes_internos_dos_moldes():
    result = run_module("fluency.judge.frames")
    assert result.returncode == 0 and result.stdout.strip() == "OK", result.stdout + result.stderr


def test_importar_o_julgamento_nao_le_dados(tmp_path):
    """Na imagem do serviço não há data/: importar não pode depender dele, e só falha quem usa o padrão."""
    code = """
from fluency.judge import frames, item, lint, normalize, pack
try:
    frames.default_frames()
except FileNotFoundError:
    print("sem dados")
"""
    env = {"PYTHONPATH": str(ROOT / "python"), "FLUENCY_DATA": str(tmp_path / "nao-existe")}
    result = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, env=env)
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "sem dados"
