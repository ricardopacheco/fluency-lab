defmodule FluencyLab.SchemaTest do
  @moduledoc "O que vale para o banco inteiro, e não dá para ver em cada contexto."
  use FluencyLab.DataCase, async: false

  @tables ~w(content_loads content_items content_item_versions content_rules content_cards
             settings_versions attempts attempt_support_events item_discards speech_models)

  # O que o banco sabe da gravação, que fica em arquivo (FluencyLab.Recordings).
  @audio_columns ~w(audio_sha256 audio_samples_sha256 audio_duration_ms)

  test "toda tabela é STRICT" do
    %{rows: rows} =
      Repo.query!("SELECT name, strict FROM pragma_table_list WHERE schema = 'main'")

    strict = Map.new(rows, fn [name, strict] -> {name, strict} end)

    for table <- @tables do
      assert strict[table] == 1, "#{table} não é STRICT"
    end
  end

  test "o conteúdo é só texto: nenhuma coluna guarda bytes, e do áudio só o hash e a duração" do
    for table <- @tables do
      %{rows: rows} = Repo.query!("SELECT name, type FROM pragma_table_info('#{table}')")

      for [name, type] <- rows do
        assert type in ["INTEGER", "TEXT"], "#{table}.#{name} é #{type}"

        if name =~ "audio",
          do: assert({table, name in @audio_columns} == {"attempts", true}, "#{table}.#{name}")
      end
    end
  end

  test "as chaves estrangeiras e o WAL estão ligados, e nenhuma aponta para o vazio" do
    assert %{rows: [[1]]} = Repo.query!("PRAGMA foreign_keys")
    assert %{rows: [["wal"]]} = Repo.query!("PRAGMA journal_mode")
    assert %{rows: []} = Repo.query!("PRAGMA foreign_key_check")
  end

  test "o synchronous em vigor na conexão é full: 2 (decisão do usuário, 2026-11-02)" do
    assert %{rows: [[2]]} = Repo.query!("PRAGMA synchronous")
  end

  test "o recursive_triggers está ligado na conexão: um REPLACE passa pelo gatilho de DELETE" do
    assert %{rows: [[1]]} = Repo.query!("PRAGMA recursive_triggers")
  end

  test "uma medida nova cabe numa migração futura, com os gatilhos do histórico no lugar" do
    # O caminho da fluência e da pronúncia (docs/08): coluna nova, vazia nas tentativas antigas.
    Repo.query!("ALTER TABLE attempts ADD COLUMN words_per_minute INTEGER")

    assert %{rows: rows} = Repo.query!("PRAGMA table_info(attempts)")
    assert Enum.any?(rows, fn [_, name | _] -> name == "words_per_minute" end)

    %{rows: triggers} =
      Repo.query!(
        "SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'attempts'"
      )

    assert ["attempts_no_update"] in triggers
    assert ["attempts_no_delete"] in triggers
  end
end
