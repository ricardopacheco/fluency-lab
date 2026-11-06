"""O alvo judge do Dockerfile, sem daemon: o .dockerignore, os passos do build e o docker-compose.yml, lidos como texto."""

import os
import re
import shutil
import subprocess
import sys

import pytest

from conftest import ROOT

DOCKERFILE = (ROOT / "Dockerfile").read_text(encoding="utf-8")
COMPOSE = (ROOT / "docker-compose.yml").read_text(encoding="utf-8")


def _pattern_matches(pattern, path):
    """Como o Docker: `*` não atravessa `/`, `**` atravessa, e casar uma pasta vale para o que está dentro."""
    regex = ""
    i = 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            regex, i = regex + "(?:.*/)?", i + 3
        elif pattern.startswith("**", i):
            regex, i = regex + ".*", i + 2
        elif pattern[i] == "*":
            regex, i = regex + "[^/]*", i + 1
        else:
            regex, i = regex + re.escape(pattern[i]), i + 1
    return re.fullmatch(regex + "(?:/.*)?", path) is not None


def in_context(path):
    """Se o .dockerignore deixa o arquivo entrar no contexto do build: a última regra que casa vale."""
    allowed = True
    for line in (ROOT / ".dockerignore").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        negated = line.startswith("!")
        pattern = line.removeprefix("!").rstrip("/")
        if _pattern_matches(pattern, path):
            allowed = negated
    return allowed


def python_files():
    for folder, subfolders, names in os.walk(ROOT / "python"):
        subfolders[:] = [s for s in subfolders if s != ".venv"]
        for name in names:
            yield (os.path.relpath(os.path.join(folder, name), ROOT))


def judge_stages():
    """O texto dos estágios do Judge, do uv-bin até o começo do app."""
    return DOCKERFILE[DOCKERFILE.index(" AS uv-bin"):DOCKERFILE.index(" AS app-build")]


def judge_block():
    """O serviço judge do docker-compose.yml: as linhas depois de `  judge:` com indentação maior."""
    lines = COMPOSE[COMPOSE.index("\n  judge:\n") + 1:].splitlines()[1:]
    block = []
    for line in lines:
        if line.strip() and not line.startswith("    "):
            break
        block.append(line)
    return "\n".join(block)


# .dockerignore


@pytest.mark.parametrize("path", [
    "python/pyproject.toml", "python/uv.lock", "python/fluency/__init__.py", "python/fluency/paths.py",
    "python/fluency/content/__init__.py", "python/fluency/content/make_pack.py",
    "python/fluency/judge/__init__.py", "python/fluency/judge/item.py", "python/fluency/judge/pack.py", "python/fluency/judge/frames.py",
    "python/fluency/judge/lint.py", "python/fluency/judge/normalize.py",
    "python/fluency/services/__init__.py", "python/fluency/services/judge.py",
    "elixir/mix.exs", "elixir/lib/fluency_lab.ex",
])
def test_entra_no_contexto(path):
    assert in_context(path), path


@pytest.mark.parametrize("path", [
    "python/.venv/bin/python", "python/tests/conftest.py", "python/fluency/pipeline/fetch.py", "python/fluency/golden_set/score.py",
    "python/fluency/reminders/make_ics.py", "python/fluency/content/build_week01.py", "python/fluency/content/__pycache__/make_pack.cpython-314.pyc",
    "python/fluency/judge/snapshot.py", "python/fluency/judge/__pycache__/lint.cpython-314.pyc", "python/fluency/services/__pycache__/judge.cpython-314.pyc",
    "python/fluency/services/speech.py", "python/fluency/speech/__init__.py", "python/fluency/speech/engines/scripted.py",
    "data/contracts/speech/v1.json", "data/contracts/speech/fixtures/silence-1500ms.flac",
    "data/content/packs/week-01/items.jsonl", "data/contracts/judge/v1.json", "storage/gravacao.wav", "storage/fluency_lab.db",
    "storage/db/fluency_lab.db", "storage/s3/fluency-lab/attempts/2026-11/W01-001/1.flac",
    "tmp/packs/current/manifest.json", ".env", "docs/03-requisitos-do-app.md", "prototyping/x", "elixir/deps/x", "README.md",
])
def test_fica_fora_do_contexto(path):
    assert not in_context(path), path


def test_a_copia_do_contexto_importa_e_tem_o_mesmo_codigo_do_julgamento(tmp_path):
    """Só o que a imagem recebe de python/: o serviço importa, sem data/, e o hash do código é o mesmo."""
    root = tmp_path / "srv"
    for rel in python_files():
        if in_context(rel):
            target = root / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / rel, target)
    code = "\n".join((
        "import fluency, fluency.services.judge as s",
        "from fluency.content.make_pack import judge_code_digest as d",
        f"assert fluency.__file__.startswith({str(root)!r}), fluency.__file__",
        "print(d(), s.app.state.service.loaded is None)",
    ))
    env = {k: v for k, v in os.environ.items() if k not in ("PYTHONPATH", "FLUENCY_DATA")}
    env |= {"PYTHONPATH": str(root / "python"), "PYTHONDONTWRITEBYTECODE": "1"}
    result = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, cwd=tmp_path, env=env)
    assert result.returncode == 0, result.stderr
    from fluency.content.make_pack import judge_code_digest

    assert result.stdout.split() == [judge_code_digest(), "True"]


# Dockerfile


def test_imagens_com_versao_fixa_e_uv_igual_ao_mise():
    uv = re.search(r'uv = "([^"]+)"', (ROOT / "mise.toml").read_text(encoding="utf-8")).group(1)
    assert f"ARG UV_IMAGE=ghcr.io/astral-sh/uv:{uv}\n" in DOCKERFILE
    assert re.search(r"ARG PYTHON_IMAGE=python:3\.14\.\d+-slim-trixie\n", DOCKERFILE)


def test_versitygw_igual_no_mise_e_no_compose():
    version = re.search(r'"github:versity/versitygw" = "([^"]+)"', (ROOT / "mise.toml").read_text(encoding="utf-8")).group(1)
    assert f"image: versity/versitygw:v{version}@sha256:" in COMPOSE


def test_estagios_do_judge():
    text = "\n".join(line for line in judge_stages().splitlines() if not line.startswith("#"))
    assert "uv sync --frozen --no-dev --extra judge" in text
    build = text[:text.index("AS judge\n")]
    assert re.search(r"^ENV .*\bUV_COMPILE_BYTECODE=1\b", build, re.M)   # o .venv já sai compilado
    assert "USER judge" in text and "useradd" in text
    final = text[text.index("AS judge\n"):]
    assert "uv" not in re.findall(r"^COPY (.*)$", final, re.M)[0].split("/")   # o uv fica só na construção
    assert "HEALTHCHECK" in final and '.venv/bin/python", "-c"' in final and "/v1/health" in final
    assert "curl" not in text and "storage" not in text
    copied = re.findall(r"^COPY (?:--\S+ )?(\S+)", text, re.M)
    assert not [source for source in copied if source.startswith("data")]


def test_app_continua_o_ultimo_alvo():
    last = re.findall(r"^FROM .*? AS (\S+)$", DOCKERFILE, re.M)[-1]
    assert last == "app"


def test_os_dois_alvos_dizem_onde_esta_o_pacote():
    """Como o JUDGE_PACK no Judge, o CONTENT_PACK no app: a imagem já aponta para o volume, sem depender do compose."""
    app = DOCKERFILE[DOCKERFILE.index(" AS app\n"):]
    assert re.search(r"^\s+CONTENT_PACK=/packs/current$", app, re.M)
    assert re.search(r"^\s+JUDGE_PACK=/packs/current$", judge_stages(), re.M)


# docker-compose.yml


def test_servico_judge_no_compose():
    block = judge_block()
    assert "target: judge" in block
    assert '- "127.0.0.1:8001:8000"' in block
    assert "- ./tmp/packs:/packs:ro" in block
    assert "JUDGE_PACK: /packs/current" in block
    assert "./storage" not in block.replace("Sem ./storage", "")
    assert "./data" not in block
