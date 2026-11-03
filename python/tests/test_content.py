"""O material commitado e os caminhos: licença, taxonomia, FLUENCY_DATA e os testes das regras fixas."""

import json
import subprocess
import sys

from conftest import LESSON, ROOT, run_module
from fluency.content.eval_linters import type_failures
from fluency.golden_set.common import load_taxonomy
from fluency.judge.lint import Linter


def lesson_items():
    return [json.loads(line) for line in (ROOT / LESSON / "items.jsonl").read_text(encoding="utf-8").splitlines()]


def test_todo_item_declara_fonte_e_licenca():
    """docs/03, "Conteúdo": cada item guarda sua fonte e sua licença."""
    for item in lesson_items():
        assert item["source"]["kind"] and item["source"]["license"], item["id"]


def test_licenca_de_cada_tipo():
    expected = {"cue_pt": "CC BY 2.0 FR", "transform": "CC BY 2.0 FR", "frame": "project-authored", "chunk": "project-authored"}
    for item in lesson_items():
        assert item["source"]["license"] == expected[item["type"]], item["id"]


def test_regras_fixas_usam_tipos_da_taxonomia():
    assert type_failures(Linter(), load_taxonomy()["error_types"]) == []


def test_tipo_fora_da_taxonomia_e_acusado():
    failures = type_failures(Linter(), {"preposition"})
    assert failures and all("fora da taxonomia" in f for f in failures)


def test_eval_linters_passa_sem_falso_positivo():
    result = run_module("fluency.content.eval_linters")
    assert result.returncode == 0, result.stdout
    assert "Testes próprios: OK" in result.stdout
    assert "Falsos positivos em frases corretas: **0**" in result.stdout


def test_testes_internos_dos_moldes():
    result = run_module("fluency.judge.frames")
    assert result.stdout.strip() == "OK"


def paths_seen(env):
    code = "from fluency import paths; print(paths.DATA, paths.CONTENT, paths.CMUDICT, sep='|')"
    result = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True,
                            env={"PYTHONPATH": str(ROOT / "python")} | env)
    return result.stdout.strip().split("|")


def test_paths_usa_data_por_padrao():
    assert paths_seen({})[0] == str(ROOT / "data")
    assert paths_seen({"FLUENCY_DATA": ""})[0] == str(ROOT / "data")


def test_paths_le_fluency_data(tmp_path):
    assert paths_seen({"FLUENCY_DATA": str(tmp_path)}) == [str(tmp_path), str(tmp_path / "content"), str(tmp_path / "cmudict/cmudict.dict")]


def test_paths_resolve_o_link_current(tmp_path):
    """Um serviço aberto em current fica preso à versão que abriu, mesmo que o link seja trocado depois."""
    (tmp_path / "v1").mkdir()
    (tmp_path / "current").symlink_to("v1")
    assert paths_seen({"FLUENCY_DATA": str(tmp_path / "current")})[0] == str(tmp_path / "v1")
