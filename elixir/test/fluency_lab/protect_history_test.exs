defmodule FluencyLab.ProtectHistoryTest do
  @moduledoc """
  O que a migração `*_protect_history.exs` fecha no próprio banco, e o que precisa continuar passando:
  a carga, a volta com `allow_older`, a aposentadoria, as tentativas e o `Settings`.
  """
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.{Attempt, Outcome}
  alias FluencyLab.Content
  alias FluencyLab.Settings

  @pack "2026.01.01-1"
  @item "T01-001"
  @other "T01-002"
  @noon ~U[2026-11-02 15:00:00Z]

  @tables ~w(content_loads content_items content_item_versions content_rules content_cards
             settings_versions attempts attempt_support_events item_discards speech_models)

  setup do
    previous = Application.fetch_env!(:fluency_lab, Attempts.Clock)
    Application.put_env(:fluency_lab, Attempts.Clock, timezone: "America/Sao_Paulo")
    on_exit(fn -> Application.put_env(:fluency_lab, Attempts.Clock, previous) end)

    root = packs_root()
    assert {:ok, %{status: :loaded}} = Content.load_pack(write_pack(root, @pack))
    %{root: root}
  end

  defp record!(item_id, result, overrides \\ []) do
    assert {:ok, %Attempt{} = attempt} =
             Attempts.record_attempt(attempt_attrs(item_id, result, loaded_pack(), overrides),
               now: @noon
             )

    attempt
  end

  # Uma linha em cada tabela protegida.
  defp fill_every_table do
    attempt = record!(@item, :errado)
    {:ok, _} = Attempts.record_support(attempt.id, :pt_opened)
    {:ok, _} = Attempts.record_support(attempt.id, :hint_shown)
    {:ok, _} = Attempts.record_discard(@item)
    attempt
  end

  defp rows(table), do: Repo.query!("SELECT * FROM #{table} ORDER BY rowid").rows
  defp snapshot, do: Map.new(@tables, &{&1, rows(&1)})

  defp columns(table, except \\ []) do
    %{rows: rows} = Repo.query!("SELECT name FROM pragma_table_info('#{table}')")
    (List.flatten(rows) -- except) |> Enum.map_join(", ", &~s("#{&1}"))
  end

  describe "INSERT OR REPLACE" do
    setup do
      %{attempt: fill_every_table()}
    end

    test "é recusado sobre uma linha que já existe, em toda tabela protegida, e nada muda" do
      before = snapshot()

      for table <- @tables, verb <- ["INSERT OR REPLACE", "REPLACE"] do
        columns = columns(table)

        assert_raise Exqlite.Error, ~r/#{table}: a linha já existe/, fn ->
          Repo.query!(
            "#{verb} INTO #{table} (#{columns}) SELECT #{columns} FROM #{table} ORDER BY rowid LIMIT 1"
          )
        end
      end

      assert snapshot() == before
    end

    test "também pela outra chave única: o número da versão, o PT da tentativa e o modelo" do
      before = snapshot()

      for {table, where} <- [
            {"content_item_versions", "true"},
            {"attempt_support_events", "kind = 'pt_opened'"},
            {"speech_models", "true"}
          ] do
        columns = columns(table, ["id"])

        assert_raise Exqlite.Error, ~r/#{table}: a linha já existe/, fn ->
          Repo.query!(
            "INSERT OR REPLACE INTO #{table} (#{columns}) SELECT #{columns} FROM #{table} WHERE #{where} LIMIT 1"
          )
        end
      end

      assert snapshot() == before
    end

    test "o upsert também, porque o gatilho vem antes do conflito: ninguém no app usa" do
      columns = columns("attempts")

      for conflict <- ["ON CONFLICT DO NOTHING", "ON CONFLICT (id) DO UPDATE SET points = 0"] do
        assert_raise Exqlite.Error, ~r/attempts: a linha já existe/, fn ->
          Repo.query!(
            "INSERT INTO attempts (#{columns}) SELECT #{columns} FROM attempts WHERE true #{conflict}",
            [],
            log: false
          )
        end
      end
    end

    test "sem o gatilho, o recursive_triggers ainda leva o REPLACE ao gatilho de DELETE" do
      # Só neste teste: a transação do sandbox desfaz o DROP.
      Repo.query!("DROP TRIGGER attempts_no_replace")
      before = rows("attempts")
      columns = columns("attempts")

      assert_raise Exqlite.Error, ~r/attempts: DELETE proibido/, fn ->
        Repo.query!(
          "INSERT OR REPLACE INTO attempts (#{columns}) SELECT #{columns} FROM attempts"
        )
      end

      assert rows("attempts") == before
    end
  end

  describe "a identidade do conteúdo" do
    test "o ID e o tipo do item não mudam" do
      for sql <- [
            "UPDATE content_items SET id = 'T09-001' WHERE id = '#{@item}'",
            "UPDATE content_items SET type = 'chunk' WHERE id = '#{@item}'"
          ] do
        assert_raise Exqlite.Error, ~r/o ID e o tipo não mudam/, fn -> Repo.query!(sql) end
      end
    end

    test "a versão atual é sempre uma versão do próprio item, no UPDATE e no INSERT" do
      other_version = Content.get_item(@other).current_version_id

      assert_raise Exqlite.Error, ~r/precisa ser deste item/, fn ->
        Repo.query!("UPDATE content_items SET current_version_id = ? WHERE id = ?", [
          other_version,
          @item
        ])
      end

      assert_raise Exqlite.Error, ~r/precisa ser deste item/, fn ->
        Repo.query!(
          "INSERT INTO content_items (id, type, current_version_id) VALUES ('T09-001', 'cue_pt', ?)",
          [other_version]
        )
      end

      assert Content.get_item(@item).current_version.item_id == @item
    end

    test "o ID da regra e a contração da ficha não mudam, e o texto muda no lugar" do
      assert_raise Exqlite.Error, ~r/content_rules: id não muda/, fn ->
        Repo.query!("UPDATE content_rules SET id = 'R-Z' WHERE id = 'R-A'")
      end

      assert_raise Exqlite.Error, ~r/content_cards: contraction não muda/, fn ->
        Repo.query!("UPDATE content_cards SET contraction = 'Im' WHERE contraction = 'I''m'")
      end

      Repo.query!("UPDATE content_rules SET id = id, reminder = 'outro' WHERE id = 'R-A'")
      Repo.query!("UPDATE content_cards SET sounds_like = 'Aim' WHERE contraction = 'I''m'")

      assert Content.get_rule("R-A").reminder == "outro"
      assert Content.get_card("I'm").sounds_like == "Aim"
    end
  end

  describe "o motivo segue o resultado" do
    test "toda combinação que o Outcome gera é aceita, com os pares da tabela de docs/08" do
      values = Settings.current().values
      results = [:certo, :errado, :nao_reconhecido]

      inputs =
        for display <- results,
            proof <- results,
            kind <- [:drill, :training_repeat, :end_of_day],
            after_error <- [false, true],
            not_understood <- [false, true],
            self_corrected <- [false, true] do
          %{
            display_result: display,
            proof_result: proof,
            kind: kind,
            after_error: after_error,
            not_understood: not_understood,
            self_corrected: self_corrected
          }
        end
        |> Enum.filter(&match?({:ok, _}, Outcome.evaluate(&1, values)))

      pairs =
        for input <- inputs, into: MapSet.new() do
          {display, overrides} = Map.pop(input, :display_result)
          attempt = record!(@item, display, Map.to_list(overrides))
          {attempt.kind, attempt.result, attempt.not_counted_reason}
        end

      assert for({:drill, result, reason} <- pairs, into: MapSet.new(), do: {result, reason}) ==
               MapSet.new([
                 {:certo, nil},
                 {:errado, nil},
                 {:nao_reconhecido, :not_recognized},
                 {:divergente, :repeat_request},
                 {:nao_entendido, :not_understood},
                 {:nao_reconhecido, :internal_mark},
                 {:divergente, :internal_mark}
               ])

      for kind <- [:training_repeat, :end_of_day] do
        assert for({^kind, result, ^kind} <- pairs, into: MapSet.new(), do: result) ==
                 MapSet.new([:certo, :errado, :nao_reconhecido, :divergente])
      end
    end

    test "o banco recusa um motivo que não é o do resultado, numa linha que os CHECK aceitariam" do
      row = Map.take(record!(@item, :certo), Attempt.__schema__(:fields) -- [:id])
      not_counted = Map.merge(row, %{counted: false, points: nil, tries_to_correct: nil})

      for {result, display, proof, reason} <- [
            {:certo, :certo, :certo, :not_recognized},
            {:errado, :errado, :errado, :internal_mark},
            {:nao_reconhecido, :nao_reconhecido, :nao_reconhecido, :repeat_request},
            {:nao_reconhecido, :nao_reconhecido, :nao_reconhecido, :not_understood},
            {:divergente, :certo, :errado, :not_recognized},
            {:divergente, :certo, :errado, :not_understood},
            {:nao_entendido, :certo, :errado, :repeat_request},
            {:nao_entendido, :certo, :errado, :internal_mark}
          ] do
        bad = %{
          not_counted
          | result: result,
            display_result: display,
            proof_result: proof,
            not_counted_reason: reason
        }

        assert_raise Exqlite.Error, ~r/o motivo de não contar não é o do resultado/, fn ->
          Repo.insert!(struct(Attempt, bad), log: false)
        end
      end

      # A mesma linha, com o par certo, entra: a recusa é só do motivo.
      good = %{
        not_counted
        | result: :nao_reconhecido,
          display_result: :nao_reconhecido,
          proof_result: :nao_reconhecido,
          not_counted_reason: :not_recognized
      }

      assert %Attempt{} = Repo.insert!(struct(Attempt, good), log: false)
    end
  end

  describe "o que continua passando" do
    test "carga, aposentadoria, volta com allow_older, recarga, tentativas e Settings", %{
      root: root
    } do
      fill_every_table()

      changed = %{item(:cue_pt, @item) | "accepted" => ["I need to sleep."]}
      changed_rule = %{rule("R-A") | "reminder" => "outro lembrete"}

      newer =
        write_pack(root, "2026.01.02-1",
          items: [changed, item(:transform, @other), item(:frame, "T01-003")],
          rules: [changed_rule, rule("R-B")],
          cards: [card("I'm")]
        )

      assert {:ok, %{status: :loaded, load: load}} = Content.load_pack(newer)
      assert load.changes["items"]["retired"] == ["T01-004"]
      assert load.changes["cards"]["retired"] == ["gonna"]
      assert Content.get_item(@item).current_version.number == 2
      assert Content.get_rule("R-A").reminder == "outro lembrete"

      assert {:ok, %{status: :loaded}} =
               Content.load_pack(Path.join(root, @pack), allow_older: true)

      assert Content.get_item(@item).current_version.number == 1
      refute Content.get_item("T01-004").retired_load_id
      refute Content.get_card("gonna").retired_load_id

      assert {:ok, %{status: :loaded}} = Content.load_pack(newer)
      assert Content.get_item(@item).current_version.number == 2

      assert {:ok, %Attempt{}} =
               Attempts.record_attempt(attempt_attrs(@other, :certo, loaded_pack()), now: @noon)

      assert {:ok, %{values: %{repeat_requests: 2}}} = Settings.update(%{repeat_requests: 2})
      assert Repo.aggregate(Content.Load, :count) == 4
    end
  end
end
