defmodule FluencyLab.SchemaTest do
  @moduledoc "O que vale para o banco inteiro, e não dá para ver em cada contexto."
  use FluencyLab.DataCase, async: false

  @tables ~w(content_loads content_items content_item_versions content_rules content_cards settings_versions)

  test "toda tabela é STRICT" do
    %{rows: rows} =
      Repo.query!("SELECT name, strict FROM pragma_table_list WHERE schema = 'main'")

    strict = Map.new(rows, fn [name, strict] -> {name, strict} end)

    for table <- @tables do
      assert strict[table] == 1, "#{table} não é STRICT"
    end
  end

  test "o conteúdo é só texto: nenhuma coluna guarda bytes, nem áudio" do
    for table <- @tables do
      %{rows: rows} = Repo.query!("SELECT name, type FROM pragma_table_info('#{table}')")

      for [name, type] <- rows do
        assert type in ["INTEGER", "TEXT"], "#{table}.#{name} é #{type}"
        refute name =~ "audio", "#{table}.#{name}"
      end
    end
  end

  test "as chaves estrangeiras e o WAL estão ligados, e nenhuma aponta para o vazio" do
    assert %{rows: [[1]]} = Repo.query!("PRAGMA foreign_keys")
    assert %{rows: [["wal"]]} = Repo.query!("PRAGMA journal_mode")
    assert %{rows: []} = Repo.query!("PRAGMA foreign_key_check")
  end
end
