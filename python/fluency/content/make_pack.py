"""Gera o pacote de conteúdo: os arquivos que o app e o Judge usam, com manifesto de versão e checksums
(docs/03, "Conteúdo"; docs/07, item 53; formato em data/README.md).

Recusa árvore do git suja, material que não esteja em reviewed, campo que a carga do app recusa e julgamento fora do
retrato, e diz o quê. O pacote espelha data/,
para o mesmo código o ler com FLUENCY_DATA=tmp/packs/current. Sem mudança no conteúdo nem no código do
julgamento, não cria versão nova.

Uso, da raiz do repositório:
  PYTHONPATH=python python3 -B -m fluency.content.make_pack                  gera em tmp/packs/<versão>/ e troca o link current
  PYTHONPATH=python python3 -B -m fluency.content.make_pack --verify [pasta] confere um pacote (sem pasta, o current)
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from datetime import datetime, timezone
from pathlib import Path

from fluency.paths import DATA, PACKS, ROOT

MANIFEST = "manifest.json"
MANIFEST_KEYS = {"version", "commit", "created_at", "content_sha256", "judge_code_sha256", "files"}
JUDGE_DIR = Path(__file__).resolve().parents[1] / "judge"
NOT_JUDGE_CODE = {"snapshot.py"}   # o retrato só confere o julgamento; mudar o retrato não muda um resultado
RULES = "content/rules/rules.jsonl"
CARDS = "content/contractions/contractions.json"
# Fora do pacote: handwritten.json, registers.json, baterias, verificações, REVIEW.md e EVAL.md.
FIXED_FILES = ("cmudict/LICENSE", "cmudict/cmudict.dict", CARDS, "content/frames/slots.json",
               "content/linters/lexicon.json", "content/linters/linters.json", RULES)
# O git sem a configuração da máquina e sem as variáveis GIT_* de quem chama (um hook as põe): um excludesFile ou um
# status.showUntrackedFiles=no de fora esconderia um arquivo novo. Sem excludesFile, o git leria o
# ~/.config/git/ignore, que é global mesmo sem configuração.
GIT_ENV = {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}


def _sha256(data):
    return hashlib.sha256(data).hexdigest()


def _jsonl(path):
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def lesson_files(data):
    return sorted(p.relative_to(data).as_posix() for p in data.glob("content/packs/*/items.jsonl"))


def pack_files(data):
    return sorted((*FIXED_FILES, *lesson_files(data)))


def _git(*args):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")} | GIT_ENV
    command = ["git", "-C", str(ROOT), "-c", f"core.excludesFile={os.devnull}", *args]
    return subprocess.run(command, capture_output=True, text=True, env=env)


def git_problems():
    """O que impede chamar o pacote de "gerado deste commit". Cada arquivo novo aparece pelo nome, mesmo numa pasta nova."""
    result = _git("status", "--porcelain", "--untracked-files=all")
    if result.returncode:
        return [f"git status falhou: {result.stderr.strip()}"]
    return [f"árvore do git suja: {line}" for line in result.stdout.splitlines()]


def _groups(data):
    """(arquivo, chave do nome, linhas) de cada item, regra e ficha."""
    groups = [(rel, "id", _jsonl(data / rel)) for rel in lesson_files(data)]
    groups.append((RULES, "id", _jsonl(data / RULES)))
    groups.append((CARDS, "contraction", json.loads((data / CARDS).read_text(encoding="utf-8"))["items"]))
    return groups


def not_reviewed(data):
    """Regra 1 da carga: só material reviewed, e cada exceção é dita pelo nome."""
    return [f"{rel}: {row.get(key, '?')} está em {row.get('status', 'sem status')!r}, não em 'reviewed'"
            for rel, key, rows in _groups(data) for row in rows if row.get("status") != "reviewed"]


def refused_by_app(data):
    """O campo que a carga do app recusa (data/README.md, "Campos de cada tipo"): um pacote que o app não carrega
    não vira o current. As listas são as do build da lição e dos validadores."""
    # Aqui: o serviço usa este módulo, e o build e os validadores ficam fora da imagem dele.
    from fluency.content import build_week01, validate_contractions, validate_rules

    allowed = {RULES: validate_rules.REQUIRED | validate_rules.OPTIONAL,
               CARDS: {*validate_contractions.REQUIRED, *validate_contractions.OPTIONAL}}
    problems = []
    for rel, key, rows in _groups(data):
        for row in rows:
            name = f"{rel}: {row.get(key, '?')}"
            fields = allowed.get(rel) or build_week01.ITEM_FIELDS.get(row.get("type"))
            if fields is None:
                problems.append(f"{name} tem o tipo {row.get('type')!r}, que a carga do app não conhece")
                continue
            problems += [f"{name} tem o campo {field!r}, que a carga do app não conhece"
                         for field in sorted(row.keys() - fields)]
            if rel == CARDS and row.get("audio") is not None:
                problems.append(f"{name} tem audio preenchido, e a carga do app o recusa até o formato dele existir")
    return problems


def snapshot_problems():
    """Um pacote não sai com o julgamento diferente do retrato gravado."""
    from fluency.judge.snapshot import SNAPSHOT, build, differences   # aqui: o serviço usa este módulo, e o retrato fica fora da imagem dele

    if not SNAPSHOT.exists():
        return [f"{SNAPSHOT} não existe: grave com fluency.judge.snapshot --write"]
    try:
        removed, added = differences(build(), SNAPSHOT.read_text(encoding="utf-8").splitlines())
    except Exception as e:   # material que o julgamento não lê, como um tipo de item desconhecido: diz, sem traceback
        return [f"o retrato não pôde ser montado: {type(e).__name__}: {e}"]
    if not removed and not added:
        return []
    return [f"o julgamento difere do retrato ({len(removed)} linha(s) saíram e {len(added)} entraram): veja fluency.judge.snapshot --check"]


def content_digest(files):
    lines = "".join(f"{path}\0{files[path]['sha256']}\n" for path in sorted(files))
    return _sha256(lines.encode("utf-8"))


def judge_code_digest():
    sources = sorted(p for p in JUDGE_DIR.glob("*.py") if p.name not in NOT_JUDGE_CODE)
    lines = "".join(f"{p.name}\0{_sha256(p.read_bytes())}\n" for p in sources)
    return _sha256(lines.encode("utf-8"))


def verify_pack(path, check_code=True):
    """Os problemas do pacote; lista vazia quer dizer íntegro. Acusa arquivo alterado, a mais ou a menos,
    link simbólico e manifesto adulterado. check_code: confere também se o pacote é deste código do julgamento."""
    path = Path(path).resolve()
    try:
        manifest = json.loads((path / MANIFEST).read_text(encoding="utf-8"))
        missing = MANIFEST_KEYS - manifest.keys()
    except (OSError, ValueError, AttributeError) as e:
        return [f"{MANIFEST} ilegível: {e}"]
    if missing:
        return [f"{MANIFEST} sem {sorted(missing)}"]

    problems = []
    if manifest["version"] != path.name:
        problems.append(f"a versão {manifest['version']!r} não é o nome da pasta {path.name!r}")
    found = set()
    for folder, subfolders, names in os.walk(path):
        for name in subfolders + names:
            if (Path(folder) / name).is_symlink():
                problems.append(f"link simbólico: {(Path(folder) / name).relative_to(path)}")
            elif name in names:
                found.add((Path(folder) / name).relative_to(path).as_posix())
    found.discard(MANIFEST)
    try:
        listed = manifest["files"]
        problems += [f"fora do manifesto: {rel}" for rel in sorted(found - listed.keys())]
        problems += [f"falta: {rel}" for rel in sorted(listed.keys() - found)]
        for rel in sorted(found & listed.keys()):
            data = (path / rel).read_bytes()
            if len(data) != listed[rel]["bytes"] or _sha256(data) != listed[rel]["sha256"]:
                problems.append(f"alterado: {rel}")
        if content_digest(listed) != manifest["content_sha256"]:
            problems.append("content_sha256 não confere com a lista de arquivos")
    except (AttributeError, KeyError, TypeError) as e:
        problems.append(f"{MANIFEST} malformado: {e!r}")
    if check_code and judge_code_digest() != manifest["judge_code_sha256"]:
        problems.append("judge_code_sha256 não confere: o código do julgamento mudou depois deste pacote")
    return problems


def next_version(packs, today):
    """Data e sequência (regra 6 da carga): 2026.10.27-1. O número nunca é reaproveitado no mesmo dia."""
    taken = [int(p.name.rpartition("-")[2]) for p in packs.glob(f"{today}-*")]
    return f"{today}-{max(taken, default=0) + 1}"


def switch_current(packs, version):
    """Troca o link de uma vez: quem abre current vê a versão velha ou a nova, nunca um meio-termo."""
    link = packs / f".current-{os.getpid()}"
    link.unlink(missing_ok=True)
    link.symlink_to(version)
    os.replace(link, packs / "current")


def make_pack():
    if DATA != (ROOT / "data").resolve():
        raise SystemExit(f"O pacote sai de data/ do repositório, mas FLUENCY_DATA aponta para {DATA}.")
    missing = [rel for rel in pack_files(DATA) if not (DATA / rel).is_file()]
    if missing or not lesson_files(DATA):
        raise SystemExit(f"Pacote recusado. Faltam arquivos: {missing or 'nenhuma lição em content/packs/'}")
    refused = git_problems() + not_reviewed(DATA) + refused_by_app(DATA) + snapshot_problems()
    if refused:
        raise SystemExit("Pacote recusado:\n  " + "\n  ".join(refused))

    # Lidos uma vez: o que vai para o manifesto são os bytes que vão para o pacote.
    contents = {rel: (DATA / rel).read_bytes() for rel in pack_files(DATA)}
    files = {rel: {"sha256": _sha256(data), "bytes": len(data)} for rel, data in contents.items()}
    content_sha, code_sha = content_digest(files), judge_code_digest()

    current = PACKS / "current"
    if current.exists():
        broken = verify_pack(current, check_code=False)
        if broken:
            raise SystemExit(f"O pacote {current.resolve().name} foi alterado; apague-o e gere de novo:\n  " + "\n  ".join(broken))
        manifest = json.loads((current / MANIFEST).read_text(encoding="utf-8"))
        if (manifest["content_sha256"], manifest["judge_code_sha256"]) == (content_sha, code_sha):
            print(f"Nada mudou: o pacote continua em {manifest['version']} ({current.resolve()}).")
            return manifest["version"]

    result = _git("rev-parse", "HEAD")
    if result.returncode:
        raise SystemExit(f"git rev-parse falhou: {result.stderr.strip()}")
    commit = result.stdout.strip()
    PACKS.mkdir(parents=True, exist_ok=True)
    version = next_version(PACKS, datetime.now().strftime("%Y.%m.%d"))
    manifest = {"version": version, "commit": commit,
                "created_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "content_sha256": content_sha, "judge_code_sha256": code_sha, "files": files}

    building = Path(tempfile.mkdtemp(prefix=".building-", dir=PACKS))
    try:
        for rel, data in contents.items():
            (building / rel).parent.mkdir(parents=True, exist_ok=True)
            (building / rel).write_bytes(data)
        (building / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        building.chmod(0o755)   # o mkdtemp cria só para o dono, e o serviço no Docker pode ser outro usuário
        final = PACKS / version
        building.rename(final)
    finally:
        shutil.rmtree(building, ignore_errors=True)
    problems = verify_pack(final)
    if problems:
        shutil.rmtree(final)
        raise SystemExit("O pacote gerado não passou na conferência:\n  " + "\n  ".join(problems))
    switch_current(PACKS, version)
    print(f"Pacote {version}: {len(files)} arquivos, {sum(f['bytes'] for f in files.values())} bytes, commit {commit[:7]}, em {final}.")
    return version


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--verify", nargs="?", const=PACKS / "current", metavar="PASTA", help="confere um pacote (sem pasta, o current)")
    args = parser.parse_args()
    if args.verify is None:
        make_pack()
        return
    problems = verify_pack(args.verify)
    if problems:
        raise SystemExit(f"Pacote recusado ({args.verify}):\n  " + "\n  ".join(problems))
    print(f"OK: pacote íntegro, {json.loads((Path(args.verify) / MANIFEST).read_text(encoding='utf-8'))['version']}.")


if __name__ == "__main__":
    main()
