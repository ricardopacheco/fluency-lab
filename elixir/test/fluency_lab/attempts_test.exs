defmodule FluencyLab.AttemptsTest do
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.{Attempt, Discard, SpeechModel, SupportEvent}
  alias FluencyLab.Content
  alias FluencyLab.Content.Load
  alias FluencyLab.Settings
  alias FluencyLab.Speech.Word

  @pack "2026.01.01-1"
  @item "T01-001"
  @other "T01-002"
  # Meio-dia em São Paulo.
  @noon ~U[2026-11-02 15:00:00Z]
  @day ~D[2026-11-02]

  setup tags do
    previous = Application.fetch_env!(:fluency_lab, Attempts.Clock)
    Application.put_env(:fluency_lab, Attempts.Clock, timezone: "America/Sao_Paulo")
    on_exit(fn -> Application.put_env(:fluency_lab, Attempts.Clock, previous) end)

    root = packs_root()

    unless tags[:no_pack] do
      assert {:ok, %{status: :loaded}} = Content.load_pack(write_pack(root, @pack))
    end

    %{root: root}
  end

  # record(:certo), record(:certo, opções), record("T01-002", :certo) e record("T01-002", :certo, opções).
  defp record(result) when is_atom(result), do: record(@item, result, [])
  defp record(result, overrides) when is_atom(result), do: record(@item, result, overrides)
  defp record(item, result) when is_binary(item), do: record(item, result, [])

  defp record(item, result, overrides) do
    {pack, overrides} = Keyword.pop_lazy(overrides, :pack, &loaded_pack/0)
    {now, overrides} = Keyword.pop(overrides, :now, @noon)

    Attempts.record_attempt(attempt_attrs(item, result, pack, overrides), now: now)
  end

  defp record!(result) when is_atom(result), do: record!(@item, result, [])
  defp record!(result, overrides) when is_atom(result), do: record!(@item, result, overrides)
  defp record!(item, result) when is_binary(item), do: record!(item, result, [])

  defp record!(item, result, overrides) do
    assert {:ok, %Attempt{} = attempt} = record(item, result, overrides)
    attempt
  end

  defp attempt_count, do: Repo.aggregate(Attempt, :count)

  describe "record_attempt/2: o contexto" do
    test "grava de onde veio cada coisa, com a versão em vigor" do
      item = Content.get_item(@item)
      settings = Settings.current()

      attempt = record!(:certo)

      assert attempt.practiced_on == @day
      assert attempt.attempted_at == ~U[2026-11-02 15:00:00.000000Z]
      assert attempt.item_id == @item
      assert attempt.item_version_id == item.current_version_id
      assert attempt.content_load_id == Content.current_load().id
      assert attempt.settings_version_id == settings.id
      assert attempt.drill_type == :cue_pt
      assert attempt.speech_origin == :fake
      assert attempt.display_model_id == attempt.proof_model_id

      assert %SpeechModel{origin: :fake, name: "fake", time_step_ms: nil} =
               Repo.get!(SpeechModel, attempt.display_model_id)

      assert attempt.kind == :drill
    end

    test "o tipo sai do item, sem depender de quem chama" do
      assert record!("T01-003", :certo).drill_type == :frame
      assert record!("T01-004", :certo).drill_type == :chunk
    end

    test "o que volta do banco é igual ao que foi gravado, com hits e motivos" do
      hit = hit("R-A")

      attempt =
        record!(:errado,
          verdict: verdict(:errado, loaded_pack(), hits: [hit], review: [:conflito]),
          proof_verdict: verdict(:errado, loaded_pack(), review: [:lacuna_aberta, :conflito]),
          transcription: typed("She work.", "She works.")
        )

      read = Repo.get!(Attempt, attempt.id)

      assert read == attempt

      assert [%{"rule_id" => "R-A", "span" => "she work", "linter" => "LN-R-A", "start" => 0}] =
               read.hits

      assert read.proof_hits == []
      assert read.review == [:conflito, :lacuna_aberta]
      assert read.display_transcript == "She work."
      assert read.proof_transcript == "She works."
    end

    test "a transcrição vazia é gravada como vazia, e não como ausente" do
      attempt =
        record!(:nao_reconhecido,
          verdict: verdict(:nao_reconhecido, loaded_pack(), review: [:nao_reconhecido]),
          proof_verdict: verdict(:nao_reconhecido, loaded_pack(), review: [:nao_reconhecido]),
          transcription: typed("")
        )

      read = Repo.get!(Attempt, attempt.id)
      assert read.display_transcript == ""
      assert read.proof_transcript == ""
      assert read.review == [:nao_reconhecido]
    end

    test "a tabela de regras que mais dispararam sai dos hits em JSON" do
      record!(:errado, verdict: verdict(:errado, loaded_pack(), hits: [hit("R-A"), hit("R-B")]))
      record!(:errado, verdict: verdict(:errado, loaded_pack(), hits: [hit("R-A")]))

      %{rows: rows} =
        Repo.query!("""
        SELECT json_extract(hit.value, '$.rule_id') AS rule, count(*)
        FROM attempts, json_each(attempts.hits) AS hit
        WHERE attempts.practiced_on = '2026-11-02'
        GROUP BY rule ORDER BY rule
        """)

      assert rows == [["R-A", 2], ["R-B", 1]]
    end
  end

  describe "record_attempt/2: as recusas" do
    @tag :no_pack
    test "sem nenhum pacote carregado" do
      assert record(:certo, pack: @pack) == {:error, :no_pack}
      assert attempt_count() == 0
    end

    test "um item que não existe" do
      assert record("T99-999", :certo) == {:error, :unknown_item}
      assert attempt_count() == 0
    end

    test "um item aposentado", %{root: root} do
      assert {:ok, _} =
               Content.load_pack(
                 write_pack(root, "2026.01.01-2",
                   items: [item(:transform, @other), item(:frame, "T01-003")]
                 )
               )

      assert record(:certo) == {:error, :retired_item}
      assert attempt_count() == 0
    end

    test "um veredito de outra versão do pacote: regra 8 da carga" do
      expected = loaded_pack()
      other = pack_of("2025.12.31-1")

      assert record(:certo, pack: other) ==
               {:error, {:pack_mismatch, %{expected: expected, got: other}}}

      assert record(:certo, proof_verdict: verdict(:certo, other)) ==
               {:error, {:pack_mismatch, %{expected: expected, got: other}}}

      assert attempt_count() == 0
    end

    test "um veredito da mesma versão com outro conteúdo: regra 8 da carga" do
      expected = loaded_pack()
      other = %{expected | content_sha256: String.duplicate("1", 64)}

      assert record(:certo, pack: other) ==
               {:error, {:pack_mismatch, %{expected: expected, got: other}}}

      assert record(:certo, proof_verdict: verdict(:certo, other)) ==
               {:error, {:pack_mismatch, %{expected: expected, got: other}}}

      assert attempt_count() == 0
    end

    test "campos errados: diz quais, e nada entra" do
      attrs = attempt_attrs(@item, :certo, loaded_pack())

      for {field, value} <- [
            verdict: :certo,
            proof_verdict: nil,
            transcription: %{display: "a", proof: "b"},
            transcription: typed("a", "b", origin: :cloud),
            transcription: typed("a", "b", models: {"", "fake"}),
            recording: "a.flac",
            kind: :other,
            after_error: "sim",
            self_corrected: nil
          ] do
        assert Attempts.record_attempt(Map.put(attrs, field, value)) ==
                 {:error, {:invalid, [field]}}
      end

      assert Attempts.record_attempt(Map.delete(attrs, :transcription)) ==
               {:error, {:invalid, [:transcription]}}

      assert Attempts.record_attempt(Map.put(attrs, :extra, 1)) ==
               {:error, {:invalid, [:unknown_field]}}

      assert Attempts.record_attempt(item_id: @item) == {:error, {:invalid, [:attrs]}}
      assert attempt_count() == 0
    end

    test "um resultado ou um motivo fora do contrato do Judge" do
      for verdict <- [
            verdict(:quase, loaded_pack()),
            verdict(:certo, loaded_pack(), review: [:outro]),
            verdict(:errado, loaded_pack(), hits: [%{"rule_id" => "R-A"}])
          ] do
        assert {:error, {:invalid, [:verdict]}} = record(:certo, verdict: verdict)
      end

      assert attempt_count() == 0
    end

    test "transcrição que não é texto válido" do
      assert {:error, {:invalid, [:transcription]}} =
               record(:certo, transcription: typed(<<0xFF>>, ""))
    end

    test "o banco recusa uma linha que a função não gravaria" do
      attempt = record!(:certo)
      row = Map.take(attempt, Attempt.__schema__(:fields) -- [:id])

      for {bad, constraint} <- [
            {%{counted: false, not_counted_reason: nil}, "counted_is_coherent"},
            {%{counted: true, points: nil}, "counted_is_coherent"},
            {%{kind: :end_of_day, not_counted_reason: nil, counted: true}, "counted_is_coherent"},
            {%{result: :errado, tries_to_correct: nil}, "result_follows_transcripts"},
            {%{tries_to_correct: nil}, "tries_to_correct"},
            {%{points: 101}, "points_in_range"}
          ] do
        error =
          assert_raise Ecto.ConstraintError, fn ->
            Repo.insert!(struct(Attempt, Map.merge(row, bad)))
          end

        assert Exception.message(error) =~ constraint
      end
    end
  end

  describe "o que conta" do
    test "certa e errada contam, com os pontos" do
      assert %{counted: true, not_counted_reason: nil, points: 100, result: :certo} =
               record!(:certo)

      assert %{counted: true, not_counted_reason: nil, points: 0, result: :errado} =
               record!(:errado)
    end

    test "cada tentativa que não conta diz por quê, sem pontos" do
      for {overrides, result, reason} <- [
            {[result: :nao_reconhecido], :nao_reconhecido, :not_recognized},
            {[result: :certo, proof_result: :errado], :divergente, :repeat_request},
            {[result: :certo, proof_result: :errado, not_understood: true], :nao_entendido,
             :not_understood},
            {[result: :nao_reconhecido, after_error: true], :nao_reconhecido, :internal_mark},
            {[result: :certo, proof_result: :errado, after_error: true], :divergente,
             :internal_mark},
            {[result: :certo, kind: :training_repeat], :certo, :training_repeat},
            {[result: :certo, proof_result: :errado, kind: :training_repeat], :divergente,
             :training_repeat},
            {[result: :certo, kind: :end_of_day], :certo, :end_of_day},
            {[result: :errado, kind: :end_of_day], :errado, :end_of_day}
          ] do
        {first, overrides} = Keyword.pop!(overrides, :result)
        attempt = record!(first, overrides)

        assert attempt.result == result
        assert attempt.counted == false
        assert attempt.not_counted_reason == reason
        assert attempt.points == nil
        assert attempt.tries_to_correct == nil
      end
    end

    test "not_understood só vale numa divergência de uma tentativa normal" do
      assert {:error, {:invalid, [:not_understood]}} = record(:certo, not_understood: true)

      assert {:error, {:invalid, [:not_understood]}} =
               record(:certo, proof_result: :errado, not_understood: true, after_error: true)

      assert {:error, {:invalid, [:not_understood]}} =
               record(:certo, proof_result: :errado, not_understood: true, kind: :end_of_day)
    end

    test "a tentativa julgada depois de um erro conta normalmente" do
      assert %{counted: true, points: 100} = record!(:certo, after_error: true)
      assert %{counted: true, points: 0} = record!(:errado, after_error: true)
    end

    test "as divergências viram a tentativa, com o resultado de cada transcrição" do
      attempt =
        record!(:certo,
          proof_verdict: verdict(:errado, loaded_pack(), hits: [hit("R-A")]),
          transcription: typed("She works.", "She work.")
        )

      assert attempt.display_result == :certo
      assert attempt.proof_result == :errado
      assert [%{"rule_id" => "R-A"}] = attempt.proof_hits
      assert attempt.hits == []
    end
  end

  describe "autocorreção" do
    test "a certa com autocorreção vale points_self_corrected, e o sinal fica gravado" do
      assert %{points: 50, counted: true, self_corrected: true} =
               record!(:certo, self_corrected: true)
    end

    test "sem o sinal, a certa vale 100" do
      assert %{points: 100, self_corrected: false} = record!(:certo)
    end

    test "a errada com autocorreção continua valendo a errada" do
      assert %{points: 0, self_corrected: true} = record!(:errado, self_corrected: true)
    end

    test "a repetição seguinte conta normalmente: 50 e 100 dão 75" do
      record!(:certo, self_corrected: true)
      record!(:certo)

      assert Attempts.day_score(@item, @day) == 75
    end
  end

  describe "tentativas até acertar" do
    test "conta as tentativas contadas até o acerto, inclusive" do
      assert %{tries_to_correct: nil} = record!(:errado)
      assert %{tries_to_correct: nil} = record!(:errado)
      assert %{tries_to_correct: 3} = record!(:certo)
    end

    test "a primeira certa é 1, e a que não conta fica de fora" do
      record!(:nao_reconhecido)
      record!(:certo, proof_result: :errado)

      assert %{tries_to_correct: 1} = record!(:certo)
    end

    test "recomeça depois de um acerto, por item e por dia" do
      record!(:errado)
      assert %{tries_to_correct: 2} = record!(:certo)
      assert %{tries_to_correct: 1} = record!(:certo)

      assert %{tries_to_correct: 1} = record!(@other, :certo)
      record!(:errado)
      assert %{tries_to_correct: 1} = record!(:certo, now: ~U[2026-11-03 15:00:00Z])
    end
  end

  describe "a nota do dia" do
    test "errar e depois acertar dá 50: docs/07, item 59" do
      record!(:errado)
      record!(:certo)

      assert Attempts.day_score(@item, @day) == 50
    end

    test "arredonda para baixo: 100, 50 e 50 dão 66, e não 67" do
      record!(:certo)
      record!(:certo, self_corrected: true)
      record!(:certo, self_corrected: true)

      assert Attempts.day_score(@item, @day) == 66
    end

    test "é a média, e não a soma nem a última: 100, 0 e 100 dão 66" do
      record!(:certo)
      record!(:errado)
      record!(:certo)

      assert Attempts.day_score(@item, @day) == 66
    end

    test "sem tentativa que conte não há nota, o que é diferente de 0" do
      assert Attempts.day_score(@item, @day) == nil

      record!(:nao_reconhecido)
      record!(:certo, proof_result: :errado)
      assert Attempts.day_score(@item, @day) == nil
      assert Attempts.day_scores(@day) == %{}
      assert Attempts.day_average(@day) == nil

      record!(:errado)
      assert Attempts.day_score(@item, @day) == 0
      assert Attempts.day_scores(@day) == %{@item => 0}
      assert Attempts.day_average(@day) == 0
    end

    test "nenhuma das que não contam muda a nota" do
      record!(:certo)
      before = Attempts.day_score(@item, @day)
      assert before == 100

      record!(:nao_reconhecido)
      record!(:errado, proof_result: :certo)
      record!(:errado, proof_result: :certo, not_understood: true)
      record!(:nao_reconhecido, after_error: true)
      record!(:errado, kind: :training_repeat)
      record!(:errado, kind: :end_of_day)

      assert Attempts.day_score(@item, @day) == before
    end

    test "a repetição do fim do dia fica gravada, mas não muda a média" do
      record!(:errado)

      assert %{kind: :end_of_day, result: :certo, counted: false} =
               record!(:certo, kind: :end_of_day)

      assert Attempts.day_score(@item, @day) == 0
      assert Attempts.day_average(@day) == 0
    end

    test "a média do dia é a das notas dos itens, arredondada para baixo" do
      # 50 e 100, e um terceiro item só com tentativa que não conta.
      record!(:errado)
      record!(:certo)
      record!(@other, :certo)
      record!("T01-003", :nao_reconhecido)

      assert Attempts.day_scores(@day) == %{@item => 50, @other => 100}
      assert Attempts.day_average(@day) == 75
    end

    test "a média do dia também arredonda para baixo: 100, 100 e 50 dão 83" do
      record!(:certo)
      record!(@other, :certo)
      record!("T01-003", :certo, self_corrected: true)

      assert Attempts.day_average(@day) == 83
    end

    test "cada dia tem a sua nota" do
      record!(:certo)
      record!(:errado, now: ~U[2026-11-03 15:00:00Z])

      assert Attempts.day_score(@item, @day) == 100
      assert Attempts.day_score(@item, ~D[2026-11-03]) == 0
    end
  end

  describe "a versão do Settings" do
    test "a nota usa os pontos da versão de cada tentativa, não a atual" do
      old = Settings.current()
      first = record!(:certo, self_corrected: true)
      assert first.points == 50
      assert first.settings_version_id == old.id

      {:ok, new} = Settings.update(%{points_self_corrected: 80})
      second = record!(:certo, self_corrected: true)
      assert second.points == 80
      assert second.settings_version_id == new.id

      # Com a versão atual para as duas, daria 80.
      assert Attempts.day_score(@item, @day) == 65

      {:ok, _} = Settings.update(%{points_self_corrected: 10})
      assert Attempts.day_score(@item, @day) == 65
      assert Repo.get!(Attempt, first.id).points == 50
    end

    test "outros valores de acerto e erro também valem" do
      {:ok, _} = Settings.update(%{points_correct: 90, points_wrong: 10})

      record!(:certo)
      record!(:errado)

      assert Attempts.day_score(@item, @day) == 50
    end
  end

  describe "os itens que já contaram no dia" do
    test "só os que têm tentativa contada, naquele dia" do
      record!(:errado)
      record!(:certo)
      record!(@other, :nao_reconhecido)
      record!("T01-003", :certo, kind: :training_repeat)
      record!("T01-004", :certo, now: ~U[2026-11-03 15:00:00Z])

      assert Attempts.counted_item_ids(@day) == MapSet.new([@item])
      assert Attempts.counted_item_ids(~D[2026-11-03]) == MapSet.new(["T01-004"])
      assert Attempts.counted_item_ids(~D[2026-11-04]) == MapSet.new()
    end
  end

  describe "a troca de pacote no meio do dia" do
    setup %{root: root} do
      first = record!(:errado)

      changed = %{
        item(:cue_pt, @item)
        | "accepted" => ["I need to sleep.", "I need some sleep."],
          "registers" => %{"I need to sleep." => "neutral", "I need some sleep." => "neutral"}
      }

      assert {:ok, %{status: :loaded, load: load}} =
               Content.load_pack(
                 write_pack(root, "2026.01.01-2",
                   items: [
                     changed,
                     item(:transform, @other),
                     item(:frame, "T01-003"),
                     item(:chunk, "T01-004")
                   ]
                 )
               )

      %{first: first, load: load}
    end

    test "a tentativa antiga fica como estava, e a nova aponta o que vale agora", ctx do
      new_version = Content.get_item(@item).current_version_id
      assert new_version != ctx.first.item_version_id

      assert Repo.get!(Attempt, ctx.first.id) == ctx.first
      assert Content.get_item_version(ctx.first.item_version_id).number == 1

      second = record!(:certo)

      assert second.item_version_id == new_version
      assert second.content_load_id == ctx.load.id
      assert second.content_load_id != ctx.first.content_load_id
    end

    test "as duas versões entram na mesma nota, porque o item é o mesmo: regra 5 da carga" do
      record!(:certo)

      assert Attempts.day_score(@item, @day) == 50
      assert Attempts.counted_item_ids(@day) == MapSet.new([@item])
    end

    test "o veredito da versão antiga já não entra", ctx do
      old = Load.pack(Repo.get!(Load, ctx.first.content_load_id))

      assert record(:certo, pack: old) ==
               {:error, {:pack_mismatch, %{expected: Load.pack(ctx.load), got: old}}}
    end

    test "um item sem mudança continua na mesma versão, com o pacote novo gravado", ctx do
      before = Content.get_item(@other).current_version_id

      second = record!(@other, :certo)

      assert second.item_version_id == before
      assert second.content_load_id == ctx.load.id
    end
  end

  describe "a virada do dia" do
    test "a data é a local: 23:59:59 ainda é o dia, e 00:00 já é o seguinte" do
      # America/Sao_Paulo é UTC-3 hoje, então a meia-noite local é às 03:00 em UTC.
      before = record!(:certo, now: ~U[2026-11-03 02:59:59.999999Z])
      next = record!(:errado, now: ~U[2026-11-03 03:00:00Z])

      assert before.practiced_on == ~D[2026-11-02]
      assert next.practiced_on == ~D[2026-11-03]

      assert Attempts.day_score(@item, ~D[2026-11-02]) == 100
      assert Attempts.day_score(@item, ~D[2026-11-03]) == 0
    end

    test "o que já contou ontem não conta hoje" do
      record!(:certo, now: ~U[2026-11-03 02:59:59Z])

      assert Attempts.counted_item_ids(~D[2026-11-02]) == MapSet.new([@item])
      assert Attempts.counted_item_ids(~D[2026-11-03]) == MapSet.new()
    end

    test "o dia já em UTC, mas ainda não no fuso, não vira" do
      assert record!(:certo, now: ~U[2026-11-03 00:30:00Z]).practiced_on == ~D[2026-11-02]
    end

    test "today/1 calcula a mesma data" do
      assert Attempts.today(now: ~U[2026-11-03 02:59:59Z]) == ~D[2026-11-02]
      assert Attempts.today(now: ~U[2026-11-03 03:00:00Z]) == ~D[2026-11-03]
      assert %Date{} = Attempts.today()
    end

    test "trocar o fuso depois não recalcula o que já foi gravado" do
      attempt = record!(:certo, now: ~U[2026-11-03 02:59:59Z])

      Application.put_env(:fluency_lab, Attempts.Clock, timezone: "Asia/Tokyo")

      assert Repo.get!(Attempt, attempt.id).practiced_on == ~D[2026-11-02]
      assert Attempts.day_score(@item, ~D[2026-11-02]) == 100

      # A nova, no mesmo instante, já cai no fuso novo.
      assert record!(:certo, now: ~U[2026-11-03 02:59:59Z]).practiced_on == ~D[2026-11-03]
    end
  end

  describe "record_support/3" do
    setup do
      %{attempt: record!(:errado)}
    end

    test "registra cada apoio, e abrir duas vezes gera duas linhas", %{attempt: attempt} do
      now = ~U[2026-11-02 15:00:05Z]

      for kind <- [:hint_shown, :examples_seen, :examples_seen, :pt_opened] do
        assert {:ok, %SupportEvent{kind: ^kind, card_contraction: nil}} =
                 Attempts.record_support(attempt.id, kind, now: now)
      end

      assert {:ok, %SupportEvent{card_contraction: "I'm", occurred_at: occurred_at}} =
               Attempts.record_support(attempt.id, :card_opened, card: "I'm", now: now)

      assert occurred_at == ~U[2026-11-02 15:00:05.000000Z]

      assert %{hint_shown: 1, examples_seen: 2, pt_opened: 1, card_opened: 1} =
               Attempts.support_summary(@item, @day)
    end

    test "o botão PT conta uma vez por tentativa: a segunda devolve o da primeira", %{
      attempt: attempt
    } do
      assert {:ok, %SupportEvent{} = first} =
               Attempts.record_support(attempt.id, :pt_opened, now: ~U[2026-11-02 15:00:05Z])

      assert {:ok, ^first} =
               Attempts.record_support(attempt.id, :pt_opened, now: ~U[2026-11-02 15:00:09Z])

      assert %{pt_opened: 1} = Attempts.support_summary(@item, @day)
      assert Repo.aggregate(SupportEvent, :count) == 1

      # Outra tentativa, do mesmo item, tem o próprio.
      other = record!(:errado)
      assert {:ok, %SupportEvent{}} = Attempts.record_support(other.id, :pt_opened)
      assert %{pt_opened: 2} = Attempts.support_summary(@item, @day)
    end

    test "o banco também recusa o segundo PT da mesma tentativa", %{attempt: attempt} do
      {:ok, event} = Attempts.record_support(attempt.id, :pt_opened)

      assert_raise Exqlite.Error, ~r/já existe/, fn ->
        Repo.insert!(%{event | id: nil})
      end
    end

    test "não altera a tentativa", %{attempt: attempt} do
      {:ok, _} = Attempts.record_support(attempt.id, :hint_shown)

      assert Repo.get!(Attempt, attempt.id) == attempt
    end

    test "as recusas não gravam nada", %{attempt: attempt} do
      assert Attempts.record_support(attempt.id, :sidebar) == {:error, {:invalid, [:kind]}}
      assert Attempts.record_support(attempt.id, :card_opened) == {:error, {:invalid, [:card]}}

      assert Attempts.record_support(attempt.id, :hint_shown, card: "I'm") ==
               {:error, {:invalid, [:card]}}

      assert Attempts.record_support("1", :hint_shown) == {:error, {:invalid, [:attempt_id]}}
      assert Attempts.record_support(attempt.id + 1, :hint_shown) == {:error, :unknown_attempt}

      assert Attempts.record_support(attempt.id, :card_opened, card: "nope") ==
               {:error, :unknown_card}

      assert Repo.aggregate(SupportEvent, :count) == 0
    end

    test "um apoio aberto depois da meia-noite vale para o dia da tentativa", %{attempt: attempt} do
      {:ok, _} =
        Attempts.record_support(attempt.id, :examples_seen, now: ~U[2026-11-03 03:30:00Z])

      assert %{examples_seen: 1} = Attempts.support_summary(@item, @day)
      assert %{examples_seen: 0} = Attempts.support_summary(@item, ~D[2026-11-03])
    end

    test "os pedidos de repetição saem das tentativas, sem linha própria" do
      record!(:certo, proof_result: :errado)
      record!(:certo, proof_result: :errado)
      record!(:certo, proof_result: :errado, not_understood: true)
      record!(:nao_reconhecido, after_error: true)

      assert %{repeat_requests: 2} = Attempts.support_summary(@item, @day)
      assert Repo.aggregate(SupportEvent, :count) == 0
    end

    test "sem nada usado, tudo zero, inclusive em outro item" do
      assert Attempts.support_summary(@other, @day) == %{
               hint_shown: 0,
               examples_seen: 0,
               card_opened: 0,
               pt_opened: 0,
               repeat_requests: 0,
               discards: 0
             }
    end
  end

  describe "record_discard/2" do
    test "conta por item e por dia, e a data também é a local" do
      assert {:ok, %Discard{} = discard} =
               Attempts.record_discard(@item, now: ~U[2026-11-03 02:59:59Z])

      assert discard.practiced_on == ~D[2026-11-02]
      assert discard.discarded_at == ~U[2026-11-03 02:59:59.000000Z]

      {:ok, _} = Attempts.record_discard(@item, now: ~U[2026-11-03 02:59:59Z])
      {:ok, _} = Attempts.record_discard(@item, now: ~U[2026-11-03 03:00:00Z])
      {:ok, _} = Attempts.record_discard(@other, now: ~U[2026-11-03 02:59:59Z])

      assert %{discards: 2} = Attempts.support_summary(@item, ~D[2026-11-02])
      assert %{discards: 1} = Attempts.support_summary(@item, ~D[2026-11-03])
      assert %{discards: 1} = Attempts.support_summary(@other, ~D[2026-11-02])
    end

    test "um item desconhecido não conta, e um descarte não muda a nota" do
      assert Attempts.record_discard("T99-999") == {:error, :unknown_item}

      record!(:certo)
      {:ok, _} = Attempts.record_discard(@item, now: @noon)

      assert Attempts.day_score(@item, @day) == 100
      assert Repo.aggregate(Discard, :count) == 1
    end

    test "guarda só a contagem: nenhuma coluna para áudio nem transcrição" do
      assert Enum.sort(Discard.__schema__(:fields)) ==
               [:discarded_at, :id, :item_id, :practiced_on]
    end
  end

  describe "a origem da transcrição" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, :allow_fake_speech)
      on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, previous) end)
    end

    test "sem a permissão, a tentativa digitada é recusada antes de tocar no banco" do
      Application.delete_env(:fluency_lab, :allow_fake_speech)

      assert record(:certo) == {:error, :fake_speech_refused}
      assert attempt_count() == 0
    end

    test "uma permissão que não seja true também recusa" do
      Application.put_env(:fluency_lab, :allow_fake_speech, "true")

      assert record(:certo) == {:error, :fake_speech_refused}
    end

    test "sem a permissão, a origem de voz local é aceita" do
      Application.delete_env(:fluency_lab, :allow_fake_speech)

      assert %{speech_origin: :local} = record!(:certo, speech_origin: :local)
    end

    test "a origem falsa fica de fora também com o resto errado: a recusa vem primeiro" do
      Application.delete_env(:fluency_lab, :allow_fake_speech)

      assert record("T99-999", :certo) == {:error, :fake_speech_refused}
    end

    test "o banco não mistura origens, nos dois sentidos" do
      record!(:certo)

      assert {:error, {:database, message}} =
               record(:certo, speech_origin: :local)

      assert message =~ "outra origem"
      assert attempt_count() == 1

      Repo.query!("DROP TRIGGER attempts_no_delete")
      Repo.delete_all(Attempt)

      record!(:certo, speech_origin: :local)

      assert {:error, {:database, message}} = record(:certo)
      assert message =~ "outra origem"
    end
  end

  describe "a voz: os modelos, as palavras e a gravação (docs/07, item 62)" do
    setup do
      Application.delete_env(:fluency_lab, :allow_fake_speech)
      on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, true) end)
    end

    defp voice!(overrides \\ []) do
      {speech, overrides} =
        Keyword.pop_lazy(overrides, :transcription, fn -> voiced("She works.") end)

      {recording, overrides} = Keyword.pop_lazy(overrides, :recording, fn -> recording() end)

      record!(
        :certo,
        [speech_origin: :local, transcription: speech, recording: recording] ++ overrides
      )
    end

    defp models, do: Repo.all(from m in SpeechModel, order_by: m.id)

    test "grava as palavras, os dois modelos e a gravação, e lê de volta o mesmo" do
      attempt = voice!()

      assert [
               %Word{word: "She", start_ms: 0, end_ms: 750},
               %Word{word: "works.", start_ms: 750, end_ms: 1500}
             ] = attempt.display_words

      assert attempt.proof_words == attempt.display_words
      assert attempt.audio_sha256 == String.duplicate("b", 64)
      assert attempt.audio_samples_sha256 == String.duplicate("a", 64)
      assert attempt.audio_duration_ms == 1500

      assert [display, proof] = models()
      assert attempt.display_model_id == display.id
      assert attempt.proof_model_id == proof.id

      assert %SpeechModel{origin: :local, name: "tdt", time_step_ms: 10} = display
      assert display.config_sha256 == String.duplicate("d", 64)
      assert display.speech_code_sha256 == String.duplicate("c", 64)
      assert %SpeechModel{name: "ctc"} = proof

      read = Repo.get!(Attempt, attempt.id)
      assert read == attempt

      # No banco, o mesmo formato do contrato.
      %{rows: [[json]]} =
        Repo.query!("SELECT display_words FROM attempts WHERE id = ?", [attempt.id], log: false)

      assert [%{"word" => "She", "start_ms" => 0, "end_ms" => 750} | _] = Jason.decode!(json)
    end

    test "a transcrição vazia tem palavras vazias, e não ausentes" do
      attempt =
        voice!(
          transcription: voiced(""),
          verdict: verdict(:nao_reconhecido, loaded_pack()),
          proof_verdict: verdict(:nao_reconhecido, loaded_pack())
        )

      assert attempt.display_words == []
      assert Repo.get!(Attempt, attempt.id).proof_words == []
    end

    test "o mesmo modelo é a mesma linha; outra configuração ou outro código é outra" do
      voice!()
      voice!(recording: recording(1500, String.duplicate("e", 64)))
      assert length(models()) == 2

      voice!(transcription: voiced("She works.", nil, config_sha256: String.duplicate("1", 64)))

      voice!(
        transcription: voiced("She works.", nil, speech_code_sha256: String.duplicate("2", 64))
      )

      voice!(transcription: voiced("She works.", nil, time_step_ms: 80))
      voice!(transcription: voiced("She works.", nil, models: {"tdt", "tdt"}))

      assert length(models()) == 8
    end

    test "o modelo digitado é um só, com os NULL iguais" do
      Application.put_env(:fluency_lab, :allow_fake_speech, true)
      Repo.query!("DROP TRIGGER attempts_one_speech_origin")

      record!(:certo)
      record!(:errado)

      assert [%SpeechModel{origin: :fake, name: "fake", time_step_ms: nil, config_sha256: nil}] =
               models()

      assert_raise Exqlite.Error, ~r/speech_models: a linha já existe/, fn ->
        Repo.query!("INSERT INTO speech_models (origin, name) VALUES ('fake', 'fake')")
      end

      # Sem o gatilho, o índice único pela identidade também recusa.
      Repo.query!("DROP TRIGGER speech_models_no_replace")

      assert_raise Exqlite.Error, ~r/UNIQUE constraint failed/, fn ->
        Repo.query!("INSERT INTO speech_models (origin, name) VALUES ('fake', 'fake')")
      end
    end

    test "a gravação acompanha a transcrição: obrigatória na voz, proibida no texto e da mesma duração" do
      assert {:error, {:invalid, [:recording]}} =
               record(:certo, speech_origin: :local, recording: nil)

      assert {:error, {:invalid, [:recording]}} =
               record(:certo, speech_origin: :local, recording: recording(1499))

      assert {:error, {:invalid, [:recording]}} =
               record(:certo, speech_origin: :local, recording: recording(1500, "nao-e-hash"))

      Application.put_env(:fluency_lab, :allow_fake_speech, true)
      assert {:error, {:invalid, [:recording]}} = record(:certo, recording: recording())

      assert attempt_count() == 0
      assert models() == []
    end

    test "uma transcrição incoerente é recusada antes do banco" do
      local = voiced("She works.")

      for speech <- [
            # Voz sem palavras, sem resolução, sem hashes ou sem áudio.
            %{local | display: %{local.display | words: nil}},
            %{local | proof: %{local.proof | time_step_ms: nil}},
            %{local | config_sha256: nil},
            %{local | speech_code_sha256: "x"},
            %{local | audio: %{duration_ms: 1500, samples_sha256: nil}},
            %{local | audio: nil},
            # Uma palavra que não é palavra.
            %{local | display: %{local.display | words: [%{"word" => "She"}]}},
            # O texto digitado não tem tempos nem é local.
            %{typed("She works.") | origin: :local},
            %{typed("She works.") | config_sha256: String.duplicate("d", 64)}
          ] do
        assert {:error, {:invalid, [:transcription]}} = record(:certo, transcription: speech)
      end

      assert attempt_count() == 0
    end

    test "o banco amarra os modelos à origem e os tempos à resolução, mesmo à mão" do
      attempt = voice!()
      row = Map.take(attempt, Attempt.__schema__(:fields) -- [:id])
      Application.put_env(:fluency_lab, :allow_fake_speech, true)
      fake = Repo.insert!(%SpeechModel{origin: :fake, name: "fake"}, log: false)

      digital =
        Repo.insert!(
          %SpeechModel{
            origin: :local,
            name: "tdt",
            time_step_ms: 40,
            config_sha256: String.duplicate("d", 64),
            speech_code_sha256: String.duplicate("c", 64)
          },
          log: false
        )

      # O modelo do serviço roteirizado: com resolução, mas da origem falsa.
      scripted = Repo.insert!(%{digital | id: nil, origin: :fake, name: "scripted"}, log: false)

      for {change, message} <- [
            {%{display_model_id: nil}, ~r/os dois modelos precisam existir/},
            {%{proof_model_id: scripted.id}, ~r/os dois modelos precisam existir/},
            {%{display_model_id: 999_999}, ~r/os dois modelos precisam existir/}
          ] do
        assert_raise Exqlite.Error, message, fn ->
          Repo.insert!(struct(Attempt, Map.merge(row, change)), log: false)
        end
      end

      # Um modelo local sem resolução não existe, nem à mão.
      assert_raise Ecto.ConstraintError, ~r/speech_models_measured_together/, fn ->
        Repo.insert!(%SpeechModel{origin: :local, name: "x"}, log: false)
      end

      # As palavras precisam vir do modelo com resolução, e a gravação, inteira.
      no_recording = %{audio_sha256: nil, audio_samples_sha256: nil, audio_duration_ms: nil}

      for {change, error, message} <- [
            {%{display_words: nil}, Exqlite.Error,
             ~r/os tempos das palavras não seguem o modelo/},
            {%{audio_samples_sha256: nil}, Ecto.ConstraintError,
             ~r/attempts_recording_is_coherent/},
            {%{audio_sha256: "B" <> String.duplicate("b", 63)}, Ecto.ConstraintError,
             ~r/attempts_recording_is_coherent/},
            # A voz local sem gravação, com as palavras.
            {no_recording, Ecto.ConstraintError, ~r/attempts_recording_is_coherent/},
            {%{display_words: [%{word: "x"}]}, Ecto.ChangeError, ~r/display_words/}
          ] do
        assert_raise error, message, fn ->
          Repo.insert!(struct(Attempt, Map.merge(row, change)), log: false)
        end
      end

      assert %Attempt{} =
               Repo.insert!(struct(Attempt, %{row | display_model_id: digital.id}), log: false)

      # A voz do serviço roteirizado tem a origem falsa: os tempos só vêm do modelo com resolução.
      Repo.query!("DROP TRIGGER attempts_one_speech_origin")
      fake_row = %{row | speech_origin: :fake, proof_model_id: scripted.id}

      assert_raise Exqlite.Error, ~r/os tempos das palavras não seguem o modelo/, fn ->
        Repo.insert!(struct(Attempt, %{fake_row | display_model_id: fake.id}), log: false)
      end

      assert %Attempt{} =
               Repo.insert!(struct(Attempt, %{fake_row | display_model_id: scripted.id}),
                 log: false
               )
    end
  end

  describe "a imutabilidade, no próprio banco" do
    setup do
      attempt = record!(:errado)
      {:ok, support} = Attempts.record_support(attempt.id, :hint_shown)
      {:ok, discard} = Attempts.record_discard(@item)

      %{attempt: attempt, support: support, discard: discard}
    end

    for {table, column, value} <- [
          {"attempts", "points", "100"},
          {"attempts", "display_transcript", "'outra coisa'"},
          {"attempts", "practiced_on", "'2020-01-01'"},
          {"attempts", "display_model_id", "NULL"},
          {"attempts", "audio_sha256", "NULL"},
          {"attempt_support_events", "kind", "'pt_opened'"},
          {"item_discards", "practiced_on", "'2020-01-01'"},
          {"speech_models", "name", "'outro'"}
        ] do
      test "recusa UPDATE de #{table}.#{column}" do
        assert_raise Exqlite.Error, ~r/proibido/, fn ->
          Repo.query!("UPDATE #{unquote(table)} SET #{unquote(column)} = #{unquote(value)}")
        end
      end
    end

    for table <- ~w(attempts attempt_support_events item_discards speech_models) do
      test "recusa DELETE de #{table}" do
        assert_raise Exqlite.Error, ~r/proibido/, fn ->
          Repo.query!("DELETE FROM #{unquote(table)}")
        end
      end
    end

    test "um item ou uma versão do Settings apontados não somem" do
      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!("DELETE FROM content_items WHERE id = '#{@item}'")
      end

      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!("DELETE FROM settings_versions")
      end
    end

    test "carregar um pacote novo não muda nada do passado", ctx do
      assert {:ok, %{status: :loaded}} =
               Content.load_pack(
                 write_pack(ctx.root, "2026.01.01-2", items: [item(:transform, @other)])
               )

      assert Repo.get!(Attempt, ctx.attempt.id) == ctx.attempt
      assert Repo.get!(SupportEvent, ctx.support.id) == ctx.support
      assert Repo.get!(Discard, ctx.discard.id) == ctx.discard

      # O item saiu do pacote, e a nota do dia continua.
      assert Content.get_item(@item).retired_load_id
      assert Attempts.day_score(@item, ctx.attempt.practiced_on) == 0
    end

    test "a versão precisa ser a do item: nem à mão", %{attempt: attempt} do
      other_version = Content.get_item(@other).current_version_id
      row = Map.take(attempt, Attempt.__schema__(:fields) -- [:id])

      assert_raise Exqlite.Error, ~r/não são os deste item/, fn ->
        Repo.insert!(struct(Attempt, %{row | item_version_id: other_version}))
      end

      assert_raise Exqlite.Error, ~r/não são os deste item/, fn ->
        Repo.insert!(struct(Attempt, %{row | drill_type: :frame}))
      end
    end
  end

  describe "practiced_item_ids/1" do
    test "dos itens pedidos, o que já contou, em qualquer dia, do praticado por último ao mais antigo" do
      yesterday = ~U[2026-11-01 15:00:00Z]

      assert {:ok, _} =
               Attempts.record_attempt(attempt_attrs(@other, :certo, loaded_pack()),
                 now: yesterday
               )

      assert {:ok, _} =
               Attempts.record_attempt(attempt_attrs(@item, :errado, loaded_pack()), now: @noon)

      assert Attempts.practiced_item_ids([@other, @item, "T01-003"]) == [@item, @other]
    end

    test "o que ficou fora da lista não vem, nem uma lista vazia traz algo" do
      record!(@other, :certo)
      record!(@item, :certo)

      assert Attempts.practiced_item_ids([@other]) == [@other]
      assert Attempts.practiced_item_ids([]) == []
    end

    test "o que não contou fica de fora" do
      assert {:ok, _} =
               Attempts.record_attempt(attempt_attrs(@item, :nao_reconhecido, loaded_pack()),
                 now: @noon
               )

      assert Attempts.practiced_item_ids([@item]) == []
    end
  end

  describe "last_attempt_id/2" do
    test "a última tentativa do item no dia, de qualquer tipo, ou nil" do
      assert Attempts.last_attempt_id(@item, @day) == nil

      record!(:errado)
      last = record!(:nao_reconhecido)
      record!(@other, :certo)
      record!(:certo, now: ~U[2026-11-03 15:00:00Z])

      assert Attempts.last_attempt_id(@item, @day) == last.id
      assert Attempts.last_attempt_id("T01-003", @day) == nil
    end
  end

  describe "pending_hint/2: a certa que encerra o item" do
    test "uma errada depois de uma certa limpa, como de uma aba desatualizada, não para na dica" do
      record!(:certo)
      record!(:errado)

      assert Attempts.pending_hint(@item, @day) == nil
      refute MapSet.member?(Attempts.pending_hint_item_ids(@day), @item)
    end

    test "a certa com autocorreção pede a repetição, e a errada que vem dela para na dica" do
      record!(:certo, self_corrected: true)
      wrong = record!(:errado)

      assert Attempts.pending_hint(@item, @day) == wrong
      assert MapSet.member?(Attempts.pending_hint_item_ids(@day), @item)
    end

    test "a certa de outro item ou de outro dia não muda nada" do
      record!(@other, :certo)
      record!(:certo, now: ~U[2026-11-01 15:00:00Z])
      wrong = record!(:errado)

      assert Attempts.pending_hint(@item, @day) == wrong
    end
  end

  describe "as consultas" do
    # O SQL é o das próprias consultas, por Repo.to_sql/2: se uma delas mudar, o plano conferido muda junto.
    defp plan(query, kind \\ :all) do
      {sql, params} = Repo.to_sql(kind, query)
      %{rows: rows} = Repo.query!("EXPLAIN QUERY PLAN " <> sql, params)
      {sql, Enum.map_join(rows, "\n", &List.last/1)}
    end

    test "usam índice, sem varrer o histórico" do
      support = Attempts.support_summary_queries(@item, @day)

      for {name, query, indexes} <- [
            {"day_scores", Attempts.day_scores_query(@day),
             ["attempts_practiced_on_item_id_index"]},
            {"counted_item_ids", Attempts.counted_item_ids_query(@day),
             ["attempts_practiced_on_item_id_index"]},
            {"not_counted_by_item", Attempts.not_counted_by_item_query(@day),
             ["attempts_practiced_on_item_id_index"]},
            {"practiced_item_ids", Attempts.practiced_item_ids_query([@item, @other]),
             ["attempts_item_id_practiced_on_index"]},
            {"last_attempt_id", Attempts.last_attempt_id_query(@item, @day),
             ["attempts_item_id_practiced_on_index"]},
            {"pending_hints", Attempts.pending_hints_query(@day, Content.current_load().id),
             ["attempts_practiced_on_item_id_index", "INTEGER PRIMARY KEY"]},
            {"support_summary: apoios", support.events,
             ["attempts_item_id_practiced_on_index", "attempt_support_events_attempt_id_index"]},
            {"support_summary: pedidos de repetição", support.repeat_requests,
             ["attempts_item_id_practiced_on_index"]},
            {"support_summary: descartes", support.discards,
             ["item_discards_item_id_practiced_on_index"]}
          ] do
        {sql, plan} = plan(query)

        for index <- indexes, do: assert(plan =~ index, "#{name}\n#{sql}\n#{plan}")

        # Uma linha "SCAN" sobre uma tabela é a varredura; sobre uma subconsulta (s1, s2), não.
        refute plan =~ ~r/^SCAN (?!s\d)/m, "#{name}\n#{sql}\n#{plan}"
      end
    end

    test "a curva por item, que ainda não tem consulta no código, tem o índice dela" do
      # A tela por item ainda não existe (docs/08, "Esquema das tentativas"). Quando vier, entra acima.
      %{rows: rows} =
        Repo.query!(
          "EXPLAIN QUERY PLAN SELECT sum(points) FROM attempts WHERE item_id = 'x' AND practiced_on >= '2026-01-01' GROUP BY practiced_on"
        )

      assert Enum.map_join(rows, "\n", &List.last/1) =~ "attempts_item_id_practiced_on_index"
    end
  end
end
