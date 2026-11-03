"""Sem o CMUdict, ou com ele vazio, o código para: a regra do a/an nunca se desliga sem aviso (data/README.md)."""

import shutil

import pytest

from conftest import ROOT, run_module
from fluency.judge.lint import Linter, load_cmudict


def test_arquivo_ausente(tmp_path):
    with pytest.raises(FileNotFoundError, match="LN-A-AN"):
        load_cmudict(tmp_path / "cmudict.dict")


@pytest.mark.parametrize("text", ["", "\n\n", "# só comentário\n", "palavra-sem-fonema\n", "word(2) W ER1 D\n"])
def test_arquivo_sem_nenhuma_palavra(tmp_path, text):
    path = tmp_path / "cmudict.dict"
    path.write_text(text)
    with pytest.raises(ValueError, match="LN-A-AN"):
        load_cmudict(path)


def test_le_o_primeiro_fonema_da_primeira_pronuncia(tmp_path):
    path = tmp_path / "cmudict.dict"
    path.write_text("Hour AW1 ER0\nhour(2) HH AW1 R\nuser Y UW1 Z ER0 # comentário\n")
    assert load_cmudict(path) == {"hour": "AW", "user": "Y"}


def test_dicionario_real_decide_o_a_an():
    linter = Linter()
    assert [h["linter"] for h in linter.check("I ate a apple.")] == ["LN-A-AN"]
    assert [h["linter"] for h in linter.check("She is an user.")] == ["LN-A-AN"]
    assert linter.check("I ate an apple. It took an hour.") == []


@pytest.mark.parametrize("break_it", ["ausente", "vazio"])
def test_linter_para_ao_ser_criado(tmp_path, break_it):
    """Pelo caminho real: FLUENCY_DATA aponta para dados sem o dicionário, e o processo para antes de julgar."""
    data = tmp_path / "data"
    shutil.copytree(ROOT / "data/content/linters", data / "content/linters")
    if break_it == "vazio":
        (data / "cmudict").mkdir()
        (data / "cmudict/cmudict.dict").write_text("")
    result = run_module("fluency.judge.lint", "I ate a apple.", data=data)
    assert result.returncode != 0
    assert "LN-A-AN" in result.stderr
    assert "I ate a apple." not in result.stdout
