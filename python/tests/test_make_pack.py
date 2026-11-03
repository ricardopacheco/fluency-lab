"""O pacote de conteúdo: recusas, conteúdo, manifesto, versões e o verificador."""

import hashlib
import json
import re

import pytest

from conftest import BATTERIES, LESSON, ROOT, commit_all, git, replace_in_file, run_module
from fluency.content.make_pack import JUDGE_DIR, NOT_JUDGE_CODE, not_reviewed, pack_files, refused_by_app

MAKE_PACK = "fluency.content.make_pack"
EXPECTED_FILES = {"manifest.json", "cmudict/LICENSE", "cmudict/cmudict.dict", "content/contractions/contractions.json",
                  "content/frames/slots.json", "content/linters/lexicon.json", "content/linters/linters.json",
                  "content/packs/week-01/items.jsonl", "content/rules/rules.jsonl"}


def files_in(folder):
    return {p.relative_to(folder).as_posix() for p in folder.rglob("*") if p.is_file()}


def make(repo):
    return run_module(MAKE_PACK, root=repo)


def versions(repo):
    return sorted(p.name for p in (repo / "tmp/packs").iterdir() if not p.name.startswith(".") and p.name != "current")


def current_name(repo):
    return (repo / "tmp/packs/current").resolve().name


def set_first_status(path):
    replace_in_file(path, '"status":"reviewed"', '"status":"draft"')


# Recusas


def test_arvore_suja_e_recusada_e_diz_o_que_esta_sujo(repo):
    (repo / "data/content/novo.txt").write_text("x")
    result = make(repo)
    assert result.returncode != 0
    assert "suja" in result.stderr and "data/content/novo.txt" in result.stderr
    assert not (repo / "tmp/packs").exists()


def test_arquivo_commitado_alterado_tambem_suja(repo):
    replace_in_file(repo / "data/content/frames/slots.json", '"slots"', '"slots" ')
    result = make(repo)
    assert result.returncode != 0 and "slots.json" in result.stderr


def test_arquivo_numa_pasta_nova_aparece_pelo_nome(repo):
    (repo / "data/content/nova/funda").mkdir(parents=True)
    (repo / "data/content/nova/funda/x.json").write_text("{}")
    result = make(repo)
    assert result.returncode != 0 and "data/content/nova/funda/x.json" in result.stderr


def test_configuracao_do_repositorio_nao_esconde_arquivo_novo(repo):
    git(repo, "config", "status.showUntrackedFiles", "no")
    (repo / "data/content/novo.txt").write_text("x")
    assert git(repo, "status", "--porcelain") == ""   # sem o --untracked-files=all, passaria
    result = make(repo)
    assert result.returncode != 0 and "data/content/novo.txt" in result.stderr


def hide_txt(folder):
    """Uma configuração do git que esconde os .txt: o arquivo dela e o env que a faz valer, em cada nível."""
    (folder / "ignore").write_text("*.txt\n")
    (folder / "config").write_text(f"[core]\n\texcludesFile = {folder / 'ignore'}\n[status]\n\tshowUntrackedFiles = no\n")
    (folder / "git").mkdir()
    (folder / "git/ignore").write_text("*.txt\n")
    return {"global": {"GIT_CONFIG_GLOBAL": str(folder / "config")},
            "sistema": {"GIT_CONFIG_SYSTEM": str(folder / "config")},
            "ignore padrão": {"XDG_CONFIG_HOME": str(folder)}}


@pytest.mark.parametrize("level", ["global", "sistema", "ignore padrão"])
def test_configuracao_da_maquina_nao_esconde_arquivo_novo(repo, tmp_path, level):
    env = hide_txt(tmp_path)[level]
    (repo / "data/content/novo.txt").write_text("x")
    assert git(repo, "status", "--porcelain", env=env) == ""   # sem a proteção do make_pack, passaria
    result = run_module(MAKE_PACK, root=repo, env=env)
    assert result.returncode != 0 and "data/content/novo.txt" in result.stderr


def test_item_em_draft_e_recusado_e_diz_qual(repo):
    set_first_status(repo / LESSON / "items.jsonl")
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and "W01-001" in result.stderr and "draft" in result.stderr
    assert not (repo / "tmp/packs").exists()


def test_regra_em_draft_e_recusada_e_diz_qual(repo):
    path = repo / "data/content/rules/rules.jsonl"
    first = json.loads(path.read_text(encoding="utf-8").splitlines()[0])
    set_first_status(path)
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and first["id"] in result.stderr


def test_ficha_em_draft_e_recusada_e_diz_qual(repo):
    path = repo / "data/content/contractions/contractions.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    data["items"][3]["status"] = "draft"
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and data["items"][3]["contraction"] in result.stderr


def edit_jsonl(path, row_id, change):
    rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
    change(next(r for r in rows if r["id"] == row_id))
    path.write_text("".join(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n" for r in rows), encoding="utf-8")


def edit_card(path, index, change):
    data = json.loads(path.read_text(encoding="utf-8"))
    change(data["items"][index])
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return data["items"][index]["contraction"]


ITEMS = LESSON + "/items.jsonl"
RULES = "data/content/rules/rules.jsonl"
CARDS = "data/content/contractions/contractions.json"


@pytest.mark.parametrize("change, name, field", [
    (lambda repo: edit_jsonl(repo / ITEMS, "W01-001", lambda r: r.update(hint="x")), "W01-001", "'hint'"),
    # Campo de outro tipo: frames só existe em frame.
    (lambda repo: edit_jsonl(repo / ITEMS, "W01-001", lambda r: r.update(frames=["I need {THING}."])), "W01-001", "'frames'"),
    (lambda repo: edit_jsonl(repo / ITEMS, "W01-051", lambda r: r.update(accepted=["x"])), "W01-051", "'accepted'"),
    (lambda repo: edit_jsonl(repo / ITEMS, "W01-076", lambda r: r.update(type="dialogue")), "W01-076", "'dialogue'"),
    (lambda repo: edit_jsonl(repo / RULES, "R-PS-3S", lambda r: r.update(level="A1")), "R-PS-3S", "'level'"),
    (lambda repo: edit_card(repo / CARDS, 3, lambda c: c.update(ipa="x")), None, "'ipa'"),
    (lambda repo: edit_card(repo / CARDS, 3, lambda c: c.update(audio="a.mp3")), None, "audio preenchido"),
], ids=["item", "item-de-outro-tipo", "frame-com-accepted", "tipo", "regra", "ficha", "audio"])
def test_campo_que_a_carga_do_app_recusa_e_recusado(repo, change, name, field):
    """Assim, um pacote que o app recusa não vira o current."""
    name = change(repo) or name
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and "Traceback" not in result.stderr
    assert any(name in line and field in line and "carga do app" in line for line in result.stderr.splitlines()), result.stderr
    assert not (repo / "tmp/packs").exists()


def test_campo_opcional_conhecido_passa(repo):
    edit_card(repo / CARDS, 3, lambda c: c.update(sounds_like_uk="Áim"))
    edit_jsonl(repo / RULES, "R-PS-3S", lambda r: r.update(notes="x"))
    edit_jsonl(repo / ITEMS, "W01-052", lambda r: r.update(linters_off=["LN-A-AN"]))
    commit_all(repo)
    assert refused_by_app(repo / "data") == []


def test_julgamento_fora_do_retrato_e_recusado(repo):
    path = repo / "data/contracts/judge/snapshot.jsonl"
    path.write_text(path.read_text(encoding="utf-8").split("\n", 1)[1], encoding="utf-8")
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and "retrato" in result.stderr
    assert not (repo / "tmp/packs").exists()


def test_retrato_ausente_e_recusado(repo):
    (repo / "data/contracts/judge/snapshot.jsonl").unlink()
    commit_all(repo)
    result = make(repo)
    assert result.returncode != 0 and "--write" in result.stderr


def test_recusa_gerar_a_partir_de_outro_fluency_data(repo, tmp_path):
    result = run_module(MAKE_PACK, root=repo, data=tmp_path)
    assert result.returncode != 0 and "FLUENCY_DATA" in result.stderr


# Conteúdo e manifesto


def test_pacote_tem_so_o_que_o_julgamento_e_o_app_usam(built_pack):
    _, pack = built_pack
    assert files_in(pack.resolve()) == EXPECTED_FILES


def test_pacote_nao_leva_audio_nem_storage(built_pack):
    _, pack = built_pack
    for rel in files_in(pack.resolve()):
        assert not re.search(r"\.(wav|mp3|webm|ogg|flac|m4a|opus)$", rel)
        assert "storage" not in rel


def test_arquivos_iguais_aos_de_data(built_pack):
    root, pack = built_pack
    for rel in EXPECTED_FILES - {"manifest.json"}:
        assert (pack / rel).read_bytes() == (root / "data" / rel).read_bytes(), rel


def test_manifesto(built_pack):
    root, pack = built_pack
    manifest = json.loads((pack / "manifest.json").read_text(encoding="utf-8"))
    assert set(manifest) == {"version", "commit", "created_at", "content_sha256", "judge_code_sha256", "files"}
    assert re.fullmatch(r"\d{4}\.\d{2}\.\d{2}-1", manifest["version"])
    assert manifest["version"] == pack.resolve().name
    assert manifest["commit"] == git(root, "rev-parse", "HEAD").strip()
    assert re.fullmatch(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z", manifest["created_at"])
    assert re.fullmatch(r"[0-9a-f]{64}", manifest["content_sha256"])
    assert re.fullmatch(r"[0-9a-f]{64}", manifest["judge_code_sha256"])
    assert set(manifest["files"]) == EXPECTED_FILES - {"manifest.json"}
    for rel, entry in manifest["files"].items():
        data = (pack / rel).read_bytes()
        assert entry == {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}


def test_current_e_um_link_relativo(built_pack):
    _, pack = built_pack
    assert pack.is_symlink() and not pack.readlink().is_absolute()


# Versões


def test_sem_mudanca_nao_cria_versao_nova(repo):
    assert make(repo).returncode == 0
    before = versions(repo)
    second = make(repo)
    assert second.returncode == 0 and "Nada mudou" in second.stdout
    assert versions(repo) == before


def test_commit_so_de_docs_nao_cria_versao_nova(repo):
    assert make(repo).returncode == 0
    before = versions(repo)
    (repo / "NOTA.md").write_text("só documentação\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert versions(repo) == before


def test_arquivo_fora_do_pacote_nao_cria_versao_nova(repo):
    assert make(repo).returncode == 0
    before = versions(repo)
    with open(repo / LESSON / "frame-battery.jsonl", "a", encoding="utf-8") as f:
        f.write("\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert versions(repo) == before


def test_conteudo_novo_cria_versao_e_troca_o_current(repo):
    assert make(repo).returncode == 0
    first = current_name(repo)
    replace_in_file(repo / "data/content/frames/slots.json", '"slots"', '"note2": "x", "slots"')
    commit_all(repo)
    assert make(repo).returncode == 0
    second = current_name(repo)
    assert second != first and second.endswith("-2")
    assert versions(repo) == sorted([first, second])
    assert (repo / "tmp/packs" / first / "manifest.json").exists()
    assert not [p for p in (repo / "tmp/packs").iterdir() if p.name.startswith(".")]


def test_codigo_do_julgamento_novo_cria_versao(repo):
    assert make(repo).returncode == 0
    first = current_name(repo)
    with open(repo / "python/fluency/judge/normalize.py", "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert current_name(repo) != first


@pytest.mark.parametrize("module", ["item.py", "pack.py"])
def test_novos_modulos_do_julgamento_entram_no_codigo(repo, module):
    assert make(repo).returncode == 0
    first = current_name(repo)
    with open(repo / "python/fluency/judge" / module, "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert current_name(repo) != first


def test_camada_http_nao_entra_no_codigo_do_julgamento(repo):
    assert make(repo).returncode == 0
    before = versions(repo)
    with open(repo / "python/fluency/services/judge.py", "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert versions(repo) == before


def test_pasta_do_julgamento_so_tem_codigo_que_entra_no_hash():
    """O judge_code_sha256 só lê os *.py de python/fluency/judge/, sem subpastas. Uma subpasta ou um arquivo de outro
    tipo mudaria o julgamento sem mudar o hash."""
    outside = [p.name for p in JUDGE_DIR.iterdir()
               if (p.is_dir() and p.name != "__pycache__") or (not p.is_dir() and p.suffix != ".py")]
    assert outside == [], f"fora do judge_code_sha256: {outside}"
    assert NOT_JUDGE_CODE <= {p.name for p in JUDGE_DIR.glob("*.py")}


def test_mudar_o_retrato_nao_cria_versao(repo):
    assert make(repo).returncode == 0
    before = versions(repo)
    with open(repo / "python/fluency/judge/snapshot.py", "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    commit_all(repo)
    assert make(repo).returncode == 0
    assert versions(repo) == before


# Verificador


def verify(repo):
    return run_module(MAKE_PACK, "--verify", root=repo)


@pytest.fixture
def packed(repo):
    assert make(repo).returncode == 0
    assert verify(repo).returncode == 0
    return repo, repo / "tmp/packs/current"


def test_byte_alterado_e_recusado(packed):
    repo, pack = packed
    replace_in_file(pack / "content/packs/week-01/items.jsonl", "W01-001", "W01-999")
    result = verify(repo)
    assert result.returncode != 0 and "alterado: content/packs/week-01/items.jsonl" in result.stderr


def test_arquivo_a_mais_e_recusado(packed):
    repo, pack = packed
    (pack / "content/extra.json").write_text("{}")
    result = verify(repo)
    assert result.returncode != 0 and "fora do manifesto: content/extra.json" in result.stderr


def test_arquivo_a_menos_e_recusado(packed):
    repo, pack = packed
    (pack / "cmudict/cmudict.dict").unlink()
    result = verify(repo)
    assert result.returncode != 0 and "falta: cmudict/cmudict.dict" in result.stderr


def test_link_simbolico_e_recusado(packed):
    repo, pack = packed
    (pack / "content/fora").symlink_to("/etc/hostname")
    result = verify(repo)
    assert result.returncode != 0 and "link simbólico" in result.stderr


def test_manifesto_adulterado_e_recusado(packed):
    repo, pack = packed
    path = pack / "manifest.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    del manifest["files"]["cmudict/LICENSE"]
    (pack / "cmudict/LICENSE").unlink()
    path.write_text(json.dumps(manifest), encoding="utf-8")
    result = verify(repo)
    assert result.returncode != 0 and "content_sha256" in result.stderr


def test_manifesto_ilegivel_e_recusado(packed):
    repo, pack = packed
    (pack / "manifest.json").write_text("{")
    result = verify(repo)
    assert result.returncode != 0 and "ilegível" in result.stderr


def test_manifesto_malformado_e_recusado(packed):
    repo, pack = packed
    path = pack / "manifest.json"
    manifest = json.loads(path.read_text(encoding="utf-8"))
    manifest["files"] = ["cmudict/LICENSE"]
    path.write_text(json.dumps(manifest), encoding="utf-8")
    result = verify(repo)
    assert result.returncode != 0 and "malformado" in result.stderr


def test_pacote_de_outro_codigo_do_julgamento_e_recusado(packed):
    repo, _ = packed
    with open(repo / "python/fluency/judge/lint.py", "a", encoding="utf-8") as f:
        f.write("\n# mudança\n")
    result = verify(repo)
    assert result.returncode != 0 and "judge_code_sha256" in result.stderr


def test_make_pack_nao_passa_por_cima_de_pacote_alterado(packed):
    repo, pack = packed
    replace_in_file(pack / "content/frames/slots.json", '"slots"', '"slots" ')
    result = make(repo)
    assert result.returncode != 0 and "alterado" in result.stderr


# O mesmo código, sobre o pacote


def eval_frames(root, battery, data=None):
    result = run_module("fluency.content.eval_frames", "--battery", battery, root=root, data=data)
    assert result.returncode == 0, result.stderr
    return result.stdout


@pytest.mark.parametrize("battery", BATTERIES)
def test_baterias_dao_o_mesmo_resultado_sobre_o_pacote(built_pack, battery):
    root, pack = built_pack
    path = root / LESSON / battery
    assert eval_frames(root, path, data=pack) == eval_frames(root, path)


def test_bateria_cega_2_sobre_o_pacote_da_os_numeros_registrados(built_pack):
    root, pack = built_pack
    output = eval_frames(root, root / LESSON / "frame-battery-blind-2.jsonl", data=pack)
    assert "Certas (400): certo 202, não reconhecido 198, errado 0" in output
    assert "Erradas (200): errado 26 (regra fixa), não reconhecido 163 (revisão), certo 11" in output


def test_fluency_data_faz_o_codigo_ler_do_pacote(built_pack):
    root, pack = built_pack
    result = run_module("fluency.judge.lint", "He work from home.", "an developer", root=root, data=pack)
    assert result.returncode == 0, result.stderr
    assert "LN-" in result.stdout


def test_pacote_real_de_data_tem_tudo_que_o_make_pack_pede():
    """Na árvore de verdade, sem gerar nada: nada em draft e nenhum arquivo faltando."""
    assert not_reviewed(ROOT / "data") == []
    assert refused_by_app(ROOT / "data") == []
    assert all((ROOT / "data" / rel).is_file() for rel in pack_files(ROOT / "data"))
