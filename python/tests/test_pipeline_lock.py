"""O manifesto dos downloads só muda quando o que foi baixado muda (data/README.md, pipeline/)."""

import json

from fluency.pipeline import fetch


def test_update_lock_mantem_a_entrada_igual_e_avisa_da_diferente(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(fetch, "LOCK_PATH", tmp_path / "manifest.lock.json")
    old = {"url": "u", "size": 1, "sha256": "a", "fetched_at": "2026-01-01"}
    lock = {"tier1/x": old}

    fetch.update_lock(lock, "tier1/x", {**old, "fetched_at": "2026-12-01"})
    assert lock["tier1/x"] == old and not fetch.LOCK_PATH.exists()
    assert "AVISO" not in capsys.readouterr().out

    new = {**old, "sha256": "b", "fetched_at": "2026-12-01"}
    fetch.update_lock(lock, "tier1/x", new)
    fetch.update_lock(lock, "tier1/y", old)
    assert json.loads(fetch.LOCK_PATH.read_text(encoding="utf-8")) == {"tier1/x": new, "tier1/y": old}
    out = capsys.readouterr().out
    assert "AVISO: tier1/x mudou: sha256 a -> b" in out and "tier1/y" not in out
