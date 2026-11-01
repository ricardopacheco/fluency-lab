"""O retrato do julgamento: nenhum resultado muda sem que se perceba, e ele só tem texto de data/."""

import json
import re
import subprocess
import sys

from conftest import ROOT, run_module

SNAPSHOT = ROOT / "data/contracts/judge/snapshot.jsonl"
AUDIO = re.compile(r"\.(wav|mp3|webm|ogg|flac|m4a|opus)\b", re.I)


def rows():
    return [json.loads(line) for line in SNAPSHOT.read_text(encoding="utf-8").splitlines()]


def test_retrato_igual():
    result = run_module("fluency.judge.snapshot", "--check")
    assert result.returncode == 0, result.stdout + result.stderr


def test_retrato_cobre_baterias_formas_testes_e_referencia():
    all_rows = rows()
    assert {r["kind"] for r in all_rows} == {"battery", "form", "linter_test", "golden", "judge_item"}
    assert {r["source"] for r in all_rows if r["kind"] == "battery"} == {
        "week-01/frame-battery", "week-01/frame-battery-blind", "week-01/frame-battery-blind-2"}
    assert sum(r["kind"] == "battery" for r in all_rows) == 612 + 602 + 600
    assert len({r["id"] for r in all_rows if r["kind"] == "form"}) == 100
    assert len({r["id"] for r in all_rows if r["kind"] == "golden"}) == 313
    assert len({r["id"] for r in all_rows if r["kind"] == "linter_test"}) == 92
    judged = [r for r in all_rows if r["kind"] == "judge_item"]
    assert len({r["id"] for r in judged}) == 100
    assert sum(r["variant"] == "battery" for r in judged) == 612 + 602 + 600
    assert {r["type"] for r in judged if r["variant"] == "battery"} == {"frame"}
    assert {r["variant"] for r in judged} == {"battery", "accepted", "model_answer", "examples", "ellipsis_filled", "hesitation_start",
                                              "hesitation_middle", "empty", "only_hesitation", "off_list", "rule"}


def test_tipo_novo_so_acrescenta_linhas_no_fim():
    """A ordem do retrato: as linhas de judge_item vêm depois de todas as outras, e nenhuma antiga mudou de lugar."""
    kinds = [r["kind"] for r in rows()]
    first = kinds.index("judge_item")
    assert set(kinds[first:]) == {"judge_item"}
    assert "judge_item" not in kinds[:first]


def test_judge_item_igual_a_frames_judge_nas_baterias_do_retrato():
    battery = [r for r in rows() if r["kind"] == "battery"]
    judged = [r for r in rows() if r["kind"] == "judge_item" and r["variant"] == "battery"]
    pick = lambda r: (r["source"], r["id"], r["text"], r["result"], r["hits"], r["conflict"])
    assert [pick(r) for r in judged] == [pick(r) for r in battery]
    for old, new in zip(battery, judged):
        assert ("lacuna_aberta" in new["review"]) == old["open_slot"]


def test_retrato_acusa_mudanca(repo):
    assert run_module("fluency.judge.snapshot", "--check", root=repo).returncode == 0
    normalize = repo / "python/fluency/judge/normalize.py"
    normalize.write_text(normalize.read_text(encoding="utf-8").replace('(r"\'m\\b", " am"),', ""), encoding="utf-8")
    result = run_module("fluency.judge.snapshot", "--check", root=repo)
    assert result.returncode == 1 and "O julgamento mudou" in result.stdout


def test_retrato_sem_audio_e_sem_storage():
    text = SNAPSHOT.read_text(encoding="utf-8")
    assert not AUDIO.search(text)
    assert "storage" not in text
    assert str(ROOT) not in text
    assert max(len(line) for line in text.splitlines()) < 2000   # só frases; nada de áudio em base64


def test_retrato_so_abre_arquivos_de_texto_de_data():
    """Confere o que o processo abre de fato, com um audit hook, e não só o que o código promete."""
    code = """
import json, sys
opened = []
sys.addaudithook(lambda event, args: opened.append(str(args[0])) if event == "open" else None)
from fluency.judge import snapshot
snapshot.build()
print(json.dumps(opened))
"""
    result = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, cwd=ROOT,
                            env={"PYTHONPATH": str(ROOT / "python")})
    assert result.returncode == 0, result.stderr
    opened = [p for p in json.loads(result.stdout) if str(ROOT) in p and "/python/" not in p]
    assert opened
    for path in opened:
        assert path.startswith(str(ROOT / "data") + "/"), path
        assert not AUDIO.search(path)
