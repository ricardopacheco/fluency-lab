"""Os testes rodam sobre data/ e, no que grava, numa cópia limpa do repositório dentro de tmp/.

Assim eles passam com a árvore suja, e a recusa de árvore suja do make_pack é testada de verdade.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

os.environ.pop("FLUENCY_DATA", None)   # antes de importar fluency.paths
# O mise carrega o .env em todo comando (mise.toml): os limites do Judge que ele tiver não valem nos testes.
for _name in [name for name in os.environ if name.startswith("JUDGE_")]:
    del os.environ[_name]

ROOT = Path(__file__).resolve().parents[2]
LESSON = "data/content/packs/week-01"
BATTERIES = ("frame-battery.jsonl", "frame-battery-blind.jsonl", "frame-battery-blind-2.jsonl")
_CLEAN = {"PYTHONDONTWRITEBYTECODE": "1", "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull,
          "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"}


@pytest.hookimpl(tryfirst=True)
def pytest_configure(config):
    # A pasta temporária fica dentro do projeto, onde quer que o pytest seja chamado.
    if config.option.basetemp is None:
        config.option.basetemp = str(ROOT / "tmp" / "pytest")


def run_module(module, *args, root=ROOT, data=None, env=None):
    """Roda python -m fluency... como na linha de comando, com o código de root e, se pedido, FLUENCY_DATA=data.
    env: variáveis a mais, por cima das outras."""
    full = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") and k != "FLUENCY_DATA"} | _CLEAN
    full["PYTHONPATH"] = str(Path(root) / "python")
    if data is not None:
        full["FLUENCY_DATA"] = str(data)
    full |= env or {}
    return subprocess.run([sys.executable, "-m", module, *map(str, args)], capture_output=True, text=True, cwd=root, env=full)


def git(root, *args, env=None):
    full = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")} | _CLEAN | (env or {})
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True, check=True, env=full).stdout


def commit_all(root, message="teste"):
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", message)


def replace_in_file(path, old, new):
    text = path.read_text(encoding="utf-8")
    assert old in text
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def clone_pack(source, packs, version, change=None):
    """Uma versão nova de um pacote pronto, com o manifesto certo, sem rodar o make_pack. change(pasta) mexe nela."""
    from fluency.content.make_pack import MANIFEST, _sha256, content_digest

    folder = packs / version
    shutil.copytree(Path(source).resolve(), folder)
    if change:
        change(folder)
    manifest = json.loads((folder / MANIFEST).read_text(encoding="utf-8"))
    files = {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file() and p.name != MANIFEST}
    manifest["files"] = {rel: {"sha256": _sha256(data), "bytes": len(data)} for rel, data in files.items()}
    manifest["content_sha256"] = content_digest(manifest["files"])
    manifest["version"] = version
    (folder / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
    return folder


def point_current(packs, version):
    """Troca o link current como o make_pack troca."""
    from fluency.content.make_pack import switch_current

    switch_current(packs, version)
    return packs / "current"


@pytest.fixture(scope="session")
def clean_repo(tmp_path_factory):
    """Um repositório git limpo, com o código e os dados da árvore atual, para copiar em cada teste."""
    root = tmp_path_factory.mktemp("repo") / "fluency-lab"
    ignore = shutil.ignore_patterns("__pycache__", "*.pyc", ".venv", ".pytest_cache", "tests")
    shutil.copytree(ROOT / "python", root / "python", ignore=ignore)
    for folder in ("data/content", "data/cmudict", "data/contracts"):
        shutil.copytree(ROOT / folder, root / folder)
    (root / "data/golden-set").mkdir()
    shutil.copy(ROOT / "data/golden-set/items.jsonl", root / "data/golden-set/items.jsonl")   # o retrato julga estas frases
    shutil.copy(ROOT / ".gitignore", root / ".gitignore")
    git(root, "init", "-q")
    commit_all(root)
    return root


@pytest.fixture
def repo(clean_repo, tmp_path):
    """Cópia só deste teste: pode sujar, commitar e gerar pacotes à vontade."""
    root = tmp_path / "fluency-lab"
    shutil.copytree(clean_repo, root)
    return root


@pytest.fixture(scope="session")
def built_pack(clean_repo, tmp_path_factory):
    """Um pacote gerado uma vez, só para leitura: (raiz do repositório, pasta do pacote)."""
    root = tmp_path_factory.mktemp("built") / "fluency-lab"
    shutil.copytree(clean_repo, root)
    result = run_module("fluency.content.make_pack", root=root)
    assert result.returncode == 0, result.stderr
    return root, root / "tmp" / "packs" / "current"
