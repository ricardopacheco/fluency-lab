"""Baixa as fontes de conteúdo para tmp/downloads/, retomando downloads interrompidos.

Uso:
  PYTHONPATH=python python3 -m fluency.pipeline.fetch --tier 1 2        # blocos inteiros
  PYTHONPATH=python python3 -m fluency.pipeline.fetch --only tatoeba    # uma fonte
  PYTHONPATH=python python3 -m fluency.pipeline.fetch --list            # o que existe

Cada arquivo baixado entra em data/pipeline/manifest.lock.json com tamanho, sha256
e data, com o caminho relativo a tmp/downloads/. Os downloads ficam fora do git;
o manifesto fica no git para conferir os arquivos ou para baixar tudo de novo.
"""

import argparse
import hashlib
import json
import subprocess
import sys
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

from fluency.paths import DOWNLOADS, PIPELINE

SOURCES_PATH = PIPELINE / "sources.json"
LOCK_PATH = PIPELINE / "manifest.lock.json"
USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) fluency-lab/0.1 (uso pessoal)"
CHUNK = 1024 * 1024


def log(message):
    print(f"[{datetime.now():%H:%M:%S}] {message}", flush=True)


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(CHUNK), b""):
            digest.update(block)
    return digest.hexdigest()


def load_lock():
    return json.loads(LOCK_PATH.read_text(encoding="utf-8")) if LOCK_PATH.exists() else {}


def save_lock(lock):
    LOCK_PATH.write_text(json.dumps(lock, indent=2, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")


def update_lock(lock, key, entry):
    """Grava a entrada no manifesto. Igual à registrada, fora a data, a antiga fica; diferente, avisa."""
    old = lock.get(key)
    if old:
        changed = sorted(k for k in old.keys() | entry.keys() if k != "fetched_at" and old.get(k) != entry.get(k))
        if not changed:
            return
        log(f"  AVISO: {key} mudou: " + ", ".join(f"{k} {old.get(k)} -> {entry.get(k)}" for k in changed))
    lock[key] = entry
    save_lock(lock)


def download(url, target, retries=3):
    """Baixa url em target, continuando de target.part se ele existir."""
    partial = target.with_name(target.name + ".part")
    target.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(1, retries + 1):
        offset = partial.stat().st_size if partial.exists() else 0
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        if offset:
            request.add_header("Range", f"bytes={offset}-")
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                if offset and response.status != 206:
                    offset = 0  # o servidor ignorou o Range: recomeça
                with open(partial, "ab" if offset else "wb") as f:
                    while block := response.read(CHUNK):
                        f.write(block)
            partial.rename(target)
            return
        except Exception as e:  # rede instável: tenta de novo, mantendo o .part
            log(f"  tentativa {attempt}/{retries} falhou: {e}")
            time.sleep(5 * attempt)
    raise RuntimeError(f"não consegui baixar {url}")


def fetch_http(source, lock):
    for entry in source["files"]:
        path = entry["path"] if isinstance(entry, dict) else entry
        name = entry["save_as"] if isinstance(entry, dict) else Path(path).name
        target = DOWNLOADS / f"tier{source['tier']}" / source["id"] / name
        key = str(target.relative_to(DOWNLOADS))
        if target.exists() and lock.get(key, {}).get("size") == target.stat().st_size:
            log(f"  já existe: {key}")
            continue
        for base in [source["base"]] + source.get("mirrors", []):
            url = base + path
            log(f"  baixando {url}")
            try:
                download(url, target)
                break
            except RuntimeError as e:
                log(f"  {e}; tentando o próximo espelho")
        else:
            raise RuntimeError(f"nenhum espelho funcionou para {path}")
        update_lock(lock, key, {"source": source["id"], "url": url, "license": source["license"],
                                "size": target.stat().st_size, "sha256": sha256(target),
                                "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds")})


def fetch_git(source, lock):
    target = DOWNLOADS / f"tier{source['tier']}" / source["id"]
    if (target / ".git").exists():
        log(f"  atualizando {target.relative_to(DOWNLOADS)}")
        subprocess.run(["git", "-C", str(target), "pull", "--ff-only", "--quiet"], check=True)
    else:
        log(f"  clonando {source['url']}")
        target.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "clone", "--depth", "1", "--quiet", source["url"], str(target)], check=True)
    commit = subprocess.run(["git", "-C", str(target), "rev-parse", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
    update_lock(lock, str(target.relative_to(DOWNLOADS)), {"source": source["id"], "url": source["url"], "license": source["license"],
                                                           "commit": commit,
                                                           "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds")})


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--tier", type=int, nargs="*", default=[])
    parser.add_argument("--only", nargs="*", default=[])
    parser.add_argument("--list", action="store_true")
    args = parser.parse_args()

    config = json.loads(SOURCES_PATH.read_text(encoding="utf-8"))
    if args.list:
        for s in config["sources"]:
            print(f"tier {s['tier']}  {s['id']:<32} {s['method']:<5} {s['license']}")
        for m in config["manual"]:
            print(f"manual  {m['id']:<30} {m['reason']}")
        return

    selected = [s for s in config["sources"] if s["tier"] in args.tier or s["id"] in args.only]
    if not selected:
        sys.exit("nada selecionado: use --tier, --only ou --list")

    lock = load_lock()
    failures = []
    for source in selected:
        log(f"{source['id']} (tier {source['tier']})")
        try:
            (fetch_git if source["method"] == "git" else fetch_http)(source, lock)
        except Exception as e:
            log(f"  FALHOU: {e}")
            failures.append(source["id"])
    log(f"fim. falhas: {failures or 'nenhuma'}")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
