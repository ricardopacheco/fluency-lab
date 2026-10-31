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
    assert {r["kind"] for r in all_rows} == {"battery", "form", "linter_test", "golden"}
    assert {r["source"] for r in all_rows if r["kind"] == "battery"} == {
        "week-01/frame-battery", "week-01/frame-battery-blind", "week-01/frame-battery-blind-2"}
    assert sum(r["kind"] == "battery" for r in all_rows) == 612 + 602 + 600
    assert len({r["id"] for r in all_rows if r["kind"] == "form"}) == 100
    assert len({r["id"] for r in all_rows if r["kind"] == "golden"}) == 313
    assert len({r["id"] for r in all_rows if r["kind"] == "linter_test"}) == 92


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
