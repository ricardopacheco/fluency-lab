defmodule FluencyLab.Attempts.PrivacyTest do
  @moduledoc """
  As transcrições, as palavras e os `span` são a fala do usuário em texto: chegam a quem pediu, mas não a
  um `inspect`, a um log nem a um erro, em nenhum caminho de `FluencyLab.Attempts`. O nome dos modelos
  também não, porque vem do serviço como texto livre.
  """
  # O nível do Logger é global, e aqui ele desce a :debug para pegar o log de consultas do Ecto.
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.{Attempt, SpeechModel}
  alias FluencyLab.Content

  # Em :debug, cada consulta iria para a tela de quem roda os testes.
  @moduletag capture_log: true
  @pack "2026.01.01-1"
  @item "T01-001"
  @display "xqzfalanatela"
  @proof "xqzfalanaprova"
  @span "xqzfalanospan"
  @proof_span "xqzspandaprova"
  @model "xqzfalanomodelo"
  @secrets [@display, @proof, @span, @proof_span, @model]

  setup do
    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), @pack))

    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)
  end

  defp attrs(overrides \\ []) do
    attempt_attrs(
      @item,
      :errado,
      loaded_pack(),
      Keyword.merge(
        [
          verdict: verdict(:errado, loaded_pack(), hits: [hit("R-A", @span)]),
          proof_verdict: verdict(:errado, loaded_pack(), hits: [hit("R-A", @proof_span)]),
          transcription: typed(@display, @proof)
        ],
        overrides
      )
    )
  end

  defp refute_secrets(text) do
    for secret <- @secrets, do: refute(text =~ secret, "vazou #{secret}")
  end

  defp inspected(value), do: inspect(value, limit: :infinity, printable_limit: :infinity)

  # Roda `fun` com tudo no log, e confere o retorno e o log. O log precisa mostrar a consulta,
  # senão este teste passaria mesmo com o Ecto calado.
  defp assert_private(fun) do
    log =
      capture_log([level: :debug], fn ->
        result = fun.()
        refute_secrets(inspected(result))
        Repo.query!("SELECT 'sentinela do log'")
      end)

    assert log =~ "sentinela do log"
    refute_secrets(log)
    log
  end

  test "gravar não põe a fala no log, embora as consultas estejam lá" do
    log = assert_private(fn -> Attempts.record_attempt(attrs()) end)

    # A gravação em si fica fora do log, e não só os parâmetros dela.
    refute log =~ "INSERT INTO \"attempts\""
    assert log =~ "SELECT"
  end

  test "a tentativa carrega a fala, mas não a mostra num inspect" do
    assert {:ok, attempt} = Attempts.record_attempt(attrs())

    assert attempt.display_transcript == @display
    assert attempt.proof_transcript == @proof
    assert [%{"span" => @span}] = attempt.hits
    assert [%{"span" => @proof_span}] = attempt.proof_hits

    refute_secrets(inspected(attempt))
    refute_secrets(inspected({:ok, attempt}))
    refute_secrets(inspected(Repo.get!(Attempt, attempt.id)))
    refute_secrets(inspected(Ecto.Changeset.change(attempt)))
    refute_secrets(inspected(Ecto.Changeset.change(attempt, display_transcript: @display <> "2")))
  end

  test "ler do banco não põe a fala no log" do
    assert {:ok, attempt} = Attempts.record_attempt(attrs())

    assert_private(fn -> Repo.get!(Attempt, attempt.id) end)
    assert_private(fn -> Attempts.day_scores(attempt.practiced_on) end)
    assert_private(fn -> Attempts.support_summary(@item, attempt.practiced_on) end)
  end

  test "a transcrição e os atributos não mostram a fala" do
    assert inspected(typed(@display, @proof)) =~ "Transcription"
    refute_secrets(inspected(typed(@display, @proof)))
    refute_secrets(inspected(attrs()))
    refute_secrets(inspected(voice_attrs()))
  end

  # A voz: a fala nas palavras e no nome dos dois modelos.
  defp voice_attrs(overrides \\ []) do
    attrs(
      Keyword.merge(
        [
          speech_origin: :local,
          transcription: voiced(@display, @proof, models: {@model, @model <> "2"}),
          recording: recording()
        ],
        overrides
      )
    )
  end

  test "a voz não põe as palavras nem os modelos no log nem no inspect" do
    Application.delete_env(:fluency_lab, :allow_fake_speech)
    on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, true) end)

    log = assert_private(fn -> Attempts.record_attempt(voice_attrs()) end)
    refute log =~ "INSERT INTO \"speech_models\""

    attempt = Repo.one!(Attempt)
    assert [%{word: @display}] = attempt.display_words
    assert Repo.get!(SpeechModel, attempt.display_model_id).name == @model

    refute_secrets(inspected(attempt))
    refute_secrets(inspected(Repo.all(SpeechModel)))
    assert_private(fn -> Repo.get!(Attempt, attempt.id) end)
    assert_private(fn -> Attempts.record_attempt(voice_attrs(recording: nil)) end)
  end

  describe "toda recusa fica sem a fala" do
    test "campos errados" do
      for overrides <- [
            [transcription: typed(@display, @proof, models: {@model, ""})],
            [extra: @display],
            [speech_origin: @display],
            [kind: @display],
            [after_error: @display],
            [not_understood: true],
            [transcription: %{display: @display, proof: @proof}],
            [verdict: @display],
            [item_id: 123]
          ] do
        assert_private(fn -> Attempts.record_attempt(attrs(overrides)) end)
      end

      assert_private(fn -> Attempts.record_attempt(@display) end)
    end

    test "item desconhecido, pacote diferente e origem recusada" do
      assert_private(fn -> Attempts.record_attempt(attrs(item_id: "T99-999")) end)

      assert_private(fn ->
        Attempts.record_attempt(
          attrs(verdict: verdict(:errado, "2020.01.01-1", hits: [hit("R-A", @span)]))
        )
      end)

      previous = Application.fetch_env!(:fluency_lab, :allow_fake_speech)
      Application.delete_env(:fluency_lab, :allow_fake_speech)
      on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, previous) end)

      assert_private(fn -> Attempts.record_attempt(attrs()) end)
    end

    test "o banco recusa: origem misturada" do
      assert {:ok, _} = Attempts.record_attempt(attrs())

      log =
        assert_private(fn ->
          result = Attempts.record_attempt(voice_attrs())
          assert {:error, {:database, message}} = result
          assert message =~ "outra origem"
          result
        end)

      refute log =~ "INSERT INTO \"attempts\""
    end

    test "o banco recusa: uma restrição que a função não deveria violar" do
      # Só um Outcome com defeito chegaria aqui. O erro vem do banco, e não pode trazer os valores.
      assert {:ok, attempt} = Attempts.record_attempt(attrs())
      row = Map.take(attempt, Attempt.__schema__(:fields) -- [:id])

      error =
        assert_raise Ecto.ConstraintError, fn ->
          Repo.insert!(struct(Attempt, %{row | points: 101}), log: false)
        end

      refute_secrets(Exception.message(error))
    end
  end
end
