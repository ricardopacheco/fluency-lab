"""Os erros de ID do build da lição (regras 3 e 4 da carga, docs/03; data/README.md, "Os IDs dos itens")."""

import pytest

from fluency.content.build_week01 import check_ids


def items(*ids):
    return [{"id": i, "prompt": {"pt": f"frase {n}"}} for n, i in enumerate(ids)]


def error_of(*args):
    with pytest.raises(SystemExit) as e:
        check_ids(*args)
    return str(e.value)


def test_ids_certos_passam():
    check_ids(items("W01-001", "W01-002"), set(), {"W01-001", "W01-002"})


def test_item_novo_com_id_novo_passa():
    check_ids(items("W01-001", "W01-002"), set(), {"W01-001"})


def test_item_removido_e_registrado_passa():
    check_ids(items("W01-001"), {"W01-002"}, {"W01-001", "W01-002"})


def test_item_sem_id():
    message = error_of(items(None, "W01-001"), set(), set())
    assert "sem ID" in message and "frase 0" in message


@pytest.mark.parametrize("bad", ["W1-001", "W01-1", "W01-0001", "X01-001", ""])
def test_id_fora_do_formato(bad):
    assert "fora do formato" in error_of(items(bad), set(), set())


def test_id_repetido():
    assert "ID repetido: W01-001" in error_of(items("W01-001", "W01-001"), set(), set())


def test_id_aposentado_de_volta():
    assert "ID aposentado de volta na lição: W01-002" in error_of(items("W01-001", "W01-002"), {"W01-002"}, set())


def test_item_que_sumiu_sem_entrar_em_retired_ids():
    assert "W01-002 saiu da lição sem entrar em retired_ids" in error_of(items("W01-001"), set(), {"W01-001", "W01-002"})


def test_proximo_id_livre_conta_aposentados_e_os_que_sumiram():
    message = error_of(items("W01-001", None), {"W01-007"}, {"W01-001", "W01-009"})
    assert "Próximo ID livre: W01-010" in message


def test_proximo_id_livre_nao_reaproveita_aposentado():
    assert "Próximo ID livre: W01-008" in error_of(items("W01-001", None), {"W01-007"}, {"W01-001"})


def test_junta_todos_os_erros_numa_mensagem():
    message = error_of(items(None, "W01-001", "W01-001"), set(), {"W01-001", "W01-005"})
    assert "sem ID" in message and "ID repetido" in message and "W01-005 saiu" in message
