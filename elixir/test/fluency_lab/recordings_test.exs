defmodule FluencyLab.RecordingsTest do
  @moduledoc """
  As gravações no S3, com o `Storage` no Mox: a chave, quem é dono de um objeto, o envio, o que fazer depois
  de uma falha e o apagar protegido. A subida fica em `recordings/startup_test.exs`.
  """
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.RecordingsFixtures
  import Mox

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content
  alias FluencyLab.Recordings
  alias FluencyLab.Storage

  @item "T01-001"
  # Meio-dia em São Paulo.
  @noon ~U[2026-11-02 15:00:00Z]
  @leftover "attempts/2026-11/T01-001/41.flac"

  setup :verify_on_exit!

  setup do
    previous = Application.fetch_env!(:fluency_lab, Attempts.Clock)
    Application.put_env(:fluency_lab, Attempts.Clock, timezone: "America/Sao_Paulo")
    on_exit(fn -> Application.put_env(:fluency_lab, Attempts.Clock, previous) end)

    Application.delete_env(:fluency_lab, :allow_fake_speech)
    on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, true) end)

    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), "2026.01.01-1"))
    :ok
  end

  # Uma tentativa de voz com a gravação `audio`, como o drill a grava.
  defp voice!(audio \\ audio(), now \\ @noon) do
    assert {:ok, %Attempt{} = attempt} =
             Attempts.record_attempt(
               attempt_attrs(@item, :certo, loaded_pack(),
                 speech_origin: :local,
                 transcription: voiced("She works.", nil, duration_ms: audio.duration_ms),
                 recording: audio
               ),
               now: now
             )

    attempt
  end

  defp key!(attempt) do
    assert {:ok, key} = Recordings.key(attempt)
    key
  end

  describe "a chave" do
    test "attempts/<ano-mês>/<item>/<tentativa>.flac, com o mês do dia de estudo" do
      attempt = voice!()
      assert Recordings.key(attempt) == {:ok, "attempts/2026-11/T01-001/#{attempt.id}.flac"}

      # 1h de 1º de dezembro em UTC ainda é 30 de novembro em São Paulo: vale o dia de estudo.
      late = voice!(audio("b"), ~U[2026-12-01 01:00:00Z])
      assert key!(late) == "attempts/2026-11/T01-001/#{late.id}.flac"
    end

    test "um item que não serve de segmento é recusado" do
      for item_id <- ["../x", "a/b", "", ".hidden", "-x", "W01-001\n"] do
        attempt = %Attempt{id: 1, item_id: item_id, practiced_on: ~D[2026-11-02]}
        assert Recordings.key(attempt) == {:error, :unsafe_item_id}, item_id
      end
    end

    test "a leitura de volta: só o padrão inteiro" do
      assert Recordings.parse_key("attempts/2026-11/W01-001/123.flac") ==
               {:ok, %{month: "2026-11", item_id: "W01-001", id: 123}}

      for key <- [
            "attempts/2026-11/W01-001/0.flac",
            "attempts/2026-11/W01-001/012.flac",
            "attempts/2026-11/W01-001/12.wav",
            "attempts/2026-1/W01-001/12.flac",
            "attempts/2026-11/../12.flac",
            "attempts/2026-11/W01-001/sub/12.flac",
            "review/2026-11/W01-001/12.flac",
            "attempts/2026-11/W01-001/12.flac.part",
            # O `$` aceitaria a quebra de linha no fim, e a sobra seria apagada.
            "attempts/2026-11/W01-001/7.flac\n",
            # Mais de 18 dígitos não cabem num inteiro do SQLite.
            "attempts/2026-11/W01-001/1234567890123456789.flac"
          ] do
        assert Recordings.parse_key(key) == :error, inspect(key)
      end

      assert {:ok, %{id: 999_999_999_999_999_999}} =
               Recordings.parse_key("attempts/2026-11/W01-001/999999999999999999.flac")
    end
  end

  describe "quem é dono de um objeto" do
    test "sem S3 nem banco: o mesmo número, item e ano-mês; o resto do padrão é sobra; fora dele, intocável" do
      owner = %{id: 7, item_id: "T01-001", practiced_on: ~D[2026-11-02]}

      keys = [
        "attempts/2026-11/T01-001/7.flac",
        "attempts/2026-11/T01-002/7.flac",
        "attempts/2026-12/T01-001/7.flac",
        "attempts/2026-11/T01-001/8.flac",
        "attempts/2026-11/T01-001/notes.txt"
      ]

      assert Recordings.classify(keys, [owner]) == %{
               owned: ["attempts/2026-11/T01-001/7.flac"],
               leftover: [
                 "attempts/2026-11/T01-002/7.flac",
                 "attempts/2026-12/T01-001/7.flac",
                 "attempts/2026-11/T01-001/8.flac"
               ],
               foreign: ["attempts/2026-11/T01-001/notes.txt"]
             }

      assert Recordings.classify([], []) == %{owned: [], leftover: [], foreign: []}
    end

    test "as donas vêm do banco: só as tentativas com áudio" do
      attempt = voice!()

      Application.put_env(:fluency_lab, :allow_fake_speech, true)
      Repo.query!("DROP TRIGGER attempts_one_speech_origin")

      {:ok, typed} =
        Attempts.record_attempt(attempt_attrs(@item, :certo, loaded_pack()), now: @noon)

      assert Recordings.owners([attempt.id, typed.id, 999_999]) == [
               %{id: attempt.id, item_id: @item, practiced_on: ~D[2026-11-02]}
             ]
    end
  end

  describe "o envio" do
    test "o FLAC vai para a chave da tentativa" do
      audio = audio("um")
      attempt = voice!(audio)
      key = key!(attempt)
      flac = audio.flac
      expect(Storage.Mock, :put, fn ^key, ^flac -> :ok end)

      assert Recordings.upload(attempt, audio) == :ok
    end

    test "o erro do S3 volta com a chave, para depois de desfazer" do
      attempt = voice!()
      key = key!(attempt)
      expect(Storage.Mock, :put, fn ^key, _flac -> {:error, {:unavailable, :timeout}} end)

      assert Recordings.upload(attempt, audio()) ==
               {:error, {:storage, {:unavailable, :timeout}, key}}
    end
  end

  describe "depois de uma falha no envio" do
    test "ambígua (o tempo esgotado, a conexão caída, uma resposta que não se lê): sai pelo apagar protegido" do
      expect(Storage.Mock, :delete, 3, fn @leftover -> :ok end)

      for reason <- [{:unavailable, :timeout}, {:unavailable, :closed}, :out_of_contract] do
        assert Recordings.after_rollback({:storage, reason, @leftover}) == :ok
      end
    end

    test "o S3 respondeu com erro, ou nada saiu: não há o que apagar" do
      deny(Storage.Mock, :delete, 1)

      assert Recordings.after_rollback({:storage, {:status, 400}, @leftover}) == :ok
      assert Recordings.after_rollback({:storage, :not_configured, @leftover}) == :ok
      assert Recordings.after_rollback({:stale_session, :item_changed}) == :ok
    end

    @tag capture_log: true
    test "se nem o apagar funciona, fica para a limpeza da subida, com uma linha de log" do
      expect(Storage.Mock, :delete, fn @leftover -> {:error, {:unavailable, :timeout}} end)

      log =
        capture_log(fn ->
          assert Recordings.after_rollback({:storage, {:unavailable, :closed}, @leftover}) == :ok
        end)

      assert log =~ "upload to #{@leftover} failed midway"
      assert log =~ "the next start removes it"
    end
  end

  describe "o apagar protegido" do
    test "sem dona, apaga, com a vaga de escrita do banco" do
      expect(Storage.Mock, :delete, fn @leftover ->
        assert Repo.in_transaction?()
        :ok
      end)

      assert Recordings.forget(@leftover) == {:ok, :deleted}
    end

    test "com dona, ou fora do padrão, não apaga" do
      deny(Storage.Mock, :delete, 1)
      attempt = voice!()

      assert Recordings.forget(key!(attempt)) == {:ok, :kept}
      assert Recordings.forget("attempts/2026-11/T01-001/notes.txt") == {:ok, :kept}
    end

    test "a mesma tentativa com outro item ou outro mês não é dona" do
      attempt = voice!()
      other_item = "attempts/2026-11/T01-002/#{attempt.id}.flac"
      other_month = "attempts/2026-10/T01-001/#{attempt.id}.flac"
      expect(Storage.Mock, :delete, 2, fn key when key in [other_item, other_month] -> :ok end)

      assert Recordings.forget(other_item) == {:ok, :deleted}
      assert Recordings.forget(other_month) == {:ok, :deleted}
    end

    test "o erro do S3 volta como está" do
      expect(Storage.Mock, :delete, fn @leftover -> {:error, {:status, 503}} end)
      assert Recordings.forget(@leftover) == {:error, {:status, 503}}
    end
  end
end
