defmodule FluencyLab.MigrationsTest do
  @moduledoc """
  As migrações num banco à parte, em `tmp/elixir-test/`, fora do sandbox, sobre um histórico como o do banco
  de desenvolvimento:

    * a proteção do histórico roda sem mudar nenhuma linha, e o `down` dela só tira as proteções;
    * os modelos e as gravações levam o `speech_model` das tentativas digitadas para a tabela dos modelos,
      sem mudar mais nada, e recusam um histórico que não sabem levar;
    * o `down` das tentativas e o dos modelos recusam, porque apagariam o histórico.

  A tentativa antiga entra por SQL, com o `speech_model` em texto: o `Attempt` de hoje já não tem esse
  campo.
  """
  use ExUnit.Case, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.{Attempts, Content, Repo}

  @pack "2026.01.01-1"
  @noon ~U[2026-11-02 15:00:00Z]
  @first [20_261_102_120_000, 20_261_102_120_100, 20_261_102_120_200]
  @protection 20_261_103_120_000
  @recordings 20_261_103_200_000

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

  # As linhas como mapas de coluna para valor, para comparar antes e depois de uma coluna mudar.
  defp rows(table) do
    %{columns: columns, rows: rows} = Repo.query!("SELECT * FROM #{table} ORDER BY rowid")
    Enum.map(rows, &(columns |> Enum.zip(&1) |> Map.new()))
  end

  defp triggers do
    %{rows: rows} = Repo.query!("SELECT name FROM sqlite_master WHERE type = 'trigger'")
    List.flatten(rows)
  end

  defp tables do
    %{rows: rows} = Repo.query!("SELECT name FROM sqlite_master WHERE type = 'table'")
    List.flatten(rows)
  end

  # Uma tentativa como as de antes da tabela dos modelos, com o modelo num texto.
  defp legacy_attempt!(origin \\ "fake", model \\ "fake") do
    Repo.query!(
      """
      INSERT INTO attempts (practiced_on, attempted_at, item_id, item_version_id, content_load_id,
        settings_version_id, drill_type, speech_origin, speech_model, kind, display_result,
        proof_result, result, hits, proof_hits, review, self_corrected, counted, not_counted_reason,
        points, tries_to_correct, display_transcript, proof_transcript)
      SELECT '2026-11-02', '2026-11-02T15:00:00.000000Z', i.id, i.current_version_id,
        (SELECT max(id) FROM content_loads), (SELECT max(id) FROM settings_versions), i.type, ?, ?,
        'drill', 'errado', 'errado', 'errado', '[]', '[]', '[]', 0, 1, NULL, 0, NULL,
        'I need to sleep.', 'I need to sleep.'
      FROM content_items AS i WHERE i.id = 'T01-001'
      """,
      [origin, model]
    )

    %{rows: [[id]]} = Repo.query!("SELECT max(id) FROM attempts")
    id
  end

  # Um histórico como o do banco de desenvolvimento: conteúdo, tentativas digitadas, apoio e descarte.
  defp legacy_history! do
    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), @pack))
    attempt_id = legacy_attempt!()
    legacy_attempt!()
    {:ok, _} = Attempts.record_support(attempt_id, :hint_shown)
    {:ok, _} = Attempts.record_support(attempt_id, :pt_opened)
    {:ok, _} = Attempts.record_discard("T01-001")
  end

  test "a proteção roda sobre um histórico que já existe, e só ela volta", %{repo: repo} do
    assert migrate(repo, :up, to: List.last(@first)) == @first
    legacy_history!()
    before = snapshot()

    assert migrate(repo, :up, to: @protection) == [@protection]
    assert snapshot() == before
    assert "attempts_no_replace" in triggers()

    assert_raise Exqlite.Error, ~r/a linha já existe/, fn ->
      Repo.query!("INSERT OR REPLACE INTO attempts SELECT * FROM attempts")
    end

    # O down da proteção só tira os gatilhos e o índice, e o up seguinte os põe de volta.
    assert migrate(repo, :down, step: 1) == [@protection]
    refute "attempts_no_replace" in triggers()
    assert snapshot() == before
    assert migrate(repo, :up, to: @protection) == [@protection]

    # Voltar além disso apagaria o histórico: o down das tentativas recusa, e nada muda.
    assert migrate(repo, :down, step: 1) == [@protection]

    assert_raise Ecto.MigrationError, ~r/apagaria o histórico/, fn ->
      migrate(repo, :down, step: 1)
    end

    assert snapshot() == before
    assert Ecto.Migrator.migrated_versions(Repo, dynamic_repo: repo) == @first

    Supervisor.stop(repo)
  end

  test "os modelos e as gravações levam o speech_model para a tabela, sem mudar mais nada", %{
    repo: repo
  } do
    assert migrate(repo, :up, to: @protection) == @first ++ [@protection]
    legacy_history!()
    before = snapshot()
    attempts_before = rows("attempts")

    assert migrate(repo, :up, all: true) == [@recordings]

    # As outras tabelas não mudam.
    assert Map.delete(snapshot(), "attempts") == Map.delete(before, "attempts")

    # Cada tentativa guarda o que guardava, e o modelo do texto vira a referência, sem tempos nem gravação.
    assert rows("speech_models") == [
             %{
               "id" => 1,
               "origin" => "fake",
               "name" => "fake",
               "time_step_ms" => nil,
               "config_sha256" => nil,
               "speech_code_sha256" => nil
             }
           ]

    for {old, new} <- Enum.zip(attempts_before, rows("attempts")) do
      assert Map.drop(new, Map.keys(old)) == %{
               "display_model_id" => 1,
               "proof_model_id" => 1,
               "display_words" => nil,
               "proof_words" => nil,
               "audio_sha256" => nil,
               "audio_samples_sha256" => nil,
               "audio_duration_ms" => nil
             }

      assert Map.take(new, Map.keys(old)) == Map.delete(old, "speech_model")
      refute Map.has_key?(new, "speech_model")
    end

    # O gatilho de UPDATE das tentativas, que saiu para a cópia, voltou.
    assert "attempts_no_update" in triggers()

    assert_raise Exqlite.Error, ~r/attempts: UPDATE proibido/, fn ->
      Repo.query!("UPDATE attempts SET points = 100")
    end

    assert %{rows: []} = Repo.query!("PRAGMA foreign_key_check")
    assert %{rows: [["ok"]]} = Repo.query!("PRAGMA integrity_check")

    # A gravação de hoje usa o mesmo modelo digitado, sem outra linha.
    assert {:ok, attempt} =
             Attempts.record_attempt(attempt_attrs("T01-002", :certo, loaded_pack()), now: @noon)

    assert attempt.display_model_id == 1
    assert length(rows("speech_models")) == 1
    after_recording = snapshot()

    # Voltar apagaria os tempos e a ligação com as gravações: o down recusa, e nada muda.
    assert_raise Ecto.MigrationError, ~r/não volta/, fn -> migrate(repo, :down, step: 1) end
    assert snapshot() == after_recording

    assert Ecto.Migrator.migrated_versions(Repo, dynamic_repo: repo) ==
             @first ++ [@protection, @recordings]

    Supervisor.stop(repo)
  end

  for {origin, model} <- [{"local", "tdt+ctc"}, {"local", "tdt"}, {"fake", "fake+ctc"}] do
    test "um histórico de #{origin} com #{model} não tem como ganhar tempos: recusa e nada muda",
         %{
           repo: repo
         } do
      assert migrate(repo, :up, to: @protection) == @first ++ [@protection]
      # Um banco só tem uma origem: a tentativa é a única.
      assert {:ok, _} = Content.load_pack(write_pack(packs_root(), @pack))
      legacy_attempt!(unquote(origin), unquote(model))
      before = snapshot()

      assert_raise Ecto.MigrationError, ~r/só as digitadas/, fn ->
        migrate(repo, :up, all: true)
      end

      assert snapshot() == before
      refute "speech_models" in tables()
      assert Ecto.Migrator.migrated_versions(Repo, dynamic_repo: repo) == @first ++ [@protection]

      Supervisor.stop(repo)
    end
  end
end
