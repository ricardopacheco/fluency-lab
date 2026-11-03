defmodule FluencyLab.MigrationsTest do
  @moduledoc """
  As migrações num banco à parte, em `tmp/elixir-test/`, fora do sandbox: a proteção do histórico roda
  sobre um banco que já tem histórico, como o de desenvolvimento, sem mudar nenhuma linha; o `down`
  dela só tira as proteções; e o da migração das tentativas recusa, porque apagaria o histórico.
  """
  use ExUnit.Case, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.{Attempts, Content, Repo}

  @pack "2026.01.01-1"
  @noon ~U[2026-11-02 15:00:00Z]
  @first [20_261_102_120_000, 20_261_102_120_100, 20_261_102_120_200]
  @protection 20_261_103_120_000

  @tables ~w(content_loads content_items content_item_versions content_rules content_cards
             settings_versions attempts attempt_support_events item_discards)

  setup do
    path =
      Path.expand(
        "../../../tmp/elixir-test/migrations-#{System.unique_integer([:positive])}.db",
        __DIR__
      )

    {:ok, repo} =
      Repo.start_link(
        name: nil,
        database: path,
        pool: DBConnection.ConnectionPool,
        pool_size: 1
      )

    Repo.put_dynamic_repo(repo)

    on_exit(fn ->
      for suffix <- ["", "-wal", "-shm"], do: File.rm(path <> suffix)
    end)

    # O Ecto compila os arquivos de novo; o que o `mix test` já carregou não vira aviso.
    previous = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)
    on_exit(fn -> Code.put_compiler_option(:ignore_module_conflict, previous) end)

    %{repo: repo}
  end

  defp migrate(repo, direction, opts) do
    Ecto.Migrator.run(
      Repo,
      Ecto.Migrator.migrations_path(Repo),
      direction,
      [log: false, dynamic_repo: repo] ++ opts
    )
  end

  defp snapshot, do: Map.new(@tables, &{&1, Repo.query!("SELECT * FROM #{&1}").rows})

  defp triggers do
    %{rows: rows} = Repo.query!("SELECT name FROM sqlite_master WHERE type = 'trigger'")
    List.flatten(rows)
  end

  test "a proteção roda sobre um histórico que já existe, e só ela volta", %{repo: repo} do
    assert migrate(repo, :up, to: List.last(@first)) == @first

    # Um histórico como o do banco de desenvolvimento, gravado antes da proteção.
    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), @pack))

    {:ok, attempt} =
      Attempts.record_attempt(attempt_attrs("T01-001", :errado, loaded_pack()), now: @noon)

    {:ok, _} = Attempts.record_support(attempt.id, :hint_shown)
    {:ok, _} = Attempts.record_support(attempt.id, :pt_opened)
    {:ok, _} = Attempts.record_discard("T01-001")
    before = snapshot()

    assert migrate(repo, :up, all: true) == [@protection]
    assert snapshot() == before
    assert "attempts_no_replace" in triggers()

    assert_raise Exqlite.Error, ~r/a linha já existe/, fn ->
      Repo.query!("INSERT OR REPLACE INTO attempts SELECT * FROM attempts")
    end

    # O down da proteção só tira os gatilhos e o índice, e o up seguinte os põe de volta.
    assert migrate(repo, :down, step: 1) == [@protection]
    refute "attempts_no_replace" in triggers()
    assert snapshot() == before
    assert migrate(repo, :up, all: true) == [@protection]

    # Voltar além disso apagaria o histórico: o down das tentativas recusa, e nada muda.
    assert migrate(repo, :down, step: 1) == [@protection]

    assert_raise Ecto.MigrationError, ~r/apagaria o histórico/, fn ->
      migrate(repo, :down, step: 1)
    end

    assert snapshot() == before
    assert Ecto.Migrator.migrated_versions(Repo, dynamic_repo: repo) == @first

    Supervisor.stop(repo)
  end
end
