"""O julgamento e os scripts de conteúdo usam só a biblioteca padrão (docs/05 e docs/08)."""

import ast
import subprocess
import sys

import pytest

from conftest import ROOT

PACKAGE = ROOT / "python/fluency"


def imported_modules(path):
    """Os módulos importados por um arquivo, inclusive dentro de funções."""
    for node in ast.walk(ast.parse(path.read_text(encoding="utf-8"))):
        if isinstance(node, ast.Import):
            yield from (alias.name for alias in node.names)
        elif isinstance(node, ast.ImportFrom):
            assert node.level == 0, f"{path}: importação relativa"
            yield node.module


def outside_stdlib(path):
    return [m for m in imported_modules(path) if m.split(".")[0] != "fluency" and m.split(".")[0] not in sys.stdlib_module_names]


@pytest.mark.parametrize("path", sorted((PACKAGE / "judge").glob("*.py")), ids=lambda p: p.name)
def test_judge_so_importa_a_biblioteca_padrao(path):
    assert outside_stdlib(path) == []


@pytest.mark.parametrize("path", sorted((PACKAGE / "judge").glob("*.py")), ids=lambda p: p.name)
def test_judge_nao_depende_do_resto_do_projeto(path):
    ours = [m for m in imported_modules(path) if m.split(".")[0] == "fluency"]
    assert [m for m in ours if m != "fluency.paths" and not m.startswith("fluency.judge")] == []


@pytest.mark.parametrize("path", sorted((PACKAGE / "content").glob("*.py")), ids=lambda p: p.name)
def test_scripts_de_conteudo_so_importam_a_biblioteca_padrao(path):
    assert outside_stdlib(path) == []


@pytest.mark.parametrize("name", ["__init__.py", "streaminfo.py"])
def test_leitura_do_streaminfo_so_importa_a_biblioteca_padrao(name):
    """O cabeçalho do FLAC se lê sem o extra speech (docs/07, item 62)."""
    assert outside_stdlib(PACKAGE / "speech" / name) == []


def test_streaminfo_roda_sem_site_packages():
    code = f"""
import sys
sys.path.insert(0, {str(ROOT / "python")!r})
from pathlib import Path
from fluency.speech.streaminfo import check_format, read_streaminfo
info = read_streaminfo(Path({str(ROOT / "data/contracts/speech/fixtures/silence-1500ms.flac")!r}).read_bytes())
check_format(info)
assert info.duration_ms == 1500
"""
    result = subprocess.run([sys.executable, "-B", "-I", "-S", "-c", code], capture_output=True, text=True, cwd=ROOT)
    assert result.returncode == 0, result.stderr


def test_judge_e_make_pack_rodam_sem_site_packages():
    """-I -S: sem site-packages e sem PYTHONPATH. Se algo de fora fosse importado, aqui daria erro."""
    code = f"""
import sys
sys.path.insert(0, {str(ROOT / "python")!r})
from fluency.judge import frames, item, lint, normalize, pack, snapshot
from fluency.content import make_pack
assert lint.Linter().check("He work from home.")
"""
    result = subprocess.run([sys.executable, "-B", "-I", "-S", "-c", code], capture_output=True, text=True, cwd=ROOT)
    assert result.returncode == 0, result.stderr
