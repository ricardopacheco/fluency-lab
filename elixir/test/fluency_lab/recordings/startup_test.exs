defmodule FluencyLab.Recordings.StartupTest do
  @moduledoc """
  A subida com o bucket das gravações, com o `Storage` no Mox: o nome, o bucket que falta, a limpeza da
  sobra, a trava das muitas sobras, a nova tentativa enquanto o S3 não responde e o tempo total.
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
  alias FluencyLab.Recordings.Startup
  alias FluencyLab.Storage

  @moduletag capture_log: true

  @empty {:ok, %{keys: [], next: nil}}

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

  # A chave de uma tentativa de voz gravada.
  defp voice!(marker) do
    assert {:ok, %Attempt{} = attempt} =
             Attempts.record_attempt(
               attempt_attrs("T01-001", :certo, loaded_pack(),
                 speech_origin: :local,
                 transcription: voiced("She works.", nil),
                 recording: audio(marker)
               ),
               now: ~U[2026-11-02 15:00:00Z]
             )

    {:ok, key} = Recordings.key(attempt)
    key
  end

  # Para os testes andarem rápido: a nova tentativa a cada 10 ms, e 2 s no total.
  defp run(opts \\ []),
    do: with_log(fn -> Startup.run(Keyword.merge([retry_ms: 10, budget_ms: 2_000], opts)) end)

  test "um nome de bucket que o S3 não aceita impede a subida" do
    previous = Application.fetch_env!(:fluency_lab, Storage)
    on_exit(fn -> Application.put_env(:fluency_lab, Storage, previous) end)
    Application.put_env(:fluency_lab, Storage, Keyword.put(previous, :bucket, "Fluency_Lab"))

    assert_raise RuntimeError, ~r/"Fluency_Lab".*is not valid for S3/, fn -> Startup.run() end
  end

  test "sem o S3 de verdade (sem a voz, ou nos testes), a subida nem olha o bucket" do
    deny(Storage.Mock, :head_bucket, 0)
    assert Startup.start_link([]) == :ignore
  end

  describe "o bucket" do
    test "existe: só a limpeza, sem nada no log" do
      expect(Storage.Mock, :head_bucket, fn -> :ok end)
      expect(Storage.Mock, :list, fn "attempts/", nil -> @empty end)

      assert {{:ok, %{bucket: :exists, leftover: 0, deleted: 0}}, ""} = run()
    end

    test "falta, sem tentativa com áudio: o app cria, e o 409 de quem chegou antes conta como criado" do
      expect(Storage.Mock, :head_bucket, 2, fn -> {:error, {:status, 404}} end)
      expect(Storage.Mock, :create_bucket, fn -> :ok end)
      expect(Storage.Mock, :create_bucket, fn -> {:error, {:status, 409}} end)
      expect(Storage.Mock, :list, 2, fn "attempts/", nil -> @empty end)

      assert {{:ok, %{bucket: :created}}, _log} = run()
      assert {{:ok, %{bucket: :exists}}, _log} = run()
    end

    test "falta, com tentativas com áudio: não cria, o erro vai para o log, e a subida continua" do
      voice!("um")
      expect(Storage.Mock, :head_bucket, fn -> {:error, {:status, 404}} end)
      deny(Storage.Mock, :create_bucket, 0)
      deny(Storage.Mock, :list, 2)

      assert {{:error, :bucket_missing}, log} = run()
      assert log =~ "the bucket fluency-lab-test does not exist"
    end

    test "o S3 recusa: o erro vai para o log, e a subida continua" do
      expect(Storage.Mock, :head_bucket, fn -> {:error, {:status, 403}} end)
      deny(Storage.Mock, :list, 2)

      assert {{:error, {:head_bucket, {:status, 403}}}, log} = run()
      assert log =~ "the start check of the bucket fluency-lab-test failed"
    end
  end

  describe "o S3 que ainda não responde, depois de um reboot" do
    test "tenta de novo a cada intervalo, e segue quando ele responde" do
      expect(Storage.Mock, :head_bucket, 2, fn -> {:error, {:unavailable, :econnrefused}} end)
      expect(Storage.Mock, :head_bucket, fn -> :ok end)
      expect(Storage.Mock, :list, fn "attempts/", nil -> {:error, {:unavailable, :closed}} end)
      expect(Storage.Mock, :list, fn "attempts/", nil -> @empty end)

      assert {{:ok, %{bucket: :exists}}, ""} = run()
    end

    test "esgotado o tempo, desiste com o erro no log, e a subida continua" do
      stub(Storage.Mock, :head_bucket, fn -> {:error, {:unavailable, :econnrefused}} end)

      assert {{:error, {:head_bucket, {:unavailable, :econnrefused}}}, log} = run(budget_ms: 200)
      assert log =~ "failed ({:head_bucket, {:unavailable, :econnrefused}})"
    end

    test "um passo que passa do tempo total é interrompido" do
      stub(Storage.Mock, :head_bucket, fn -> Process.sleep(5_000) end)

      assert {{:error, :timeout}, log} = run(budget_ms: 100)
      assert log =~ "failed (:timeout)"
    end
  end

  describe "a limpeza da sobra" do
    setup do
      stub(Storage.Mock, :head_bucket, fn -> :ok end)
      :ok
    end

    test "página a página: apaga só a sobra, conta o que está fora do padrão e não toca no que tem dona" do
      owned = voice!("um")
      other_item = String.replace(owned, "/T01-001/", "/T01-002/")
      missing = "attempts/2026-10/T01-001/999999.flac"

      expect(Storage.Mock, :list, fn "attempts/", nil ->
        {:ok, %{keys: [owned, other_item, "attempts/notes.txt"], next: "page-2"}}
      end)

      expect(Storage.Mock, :list, fn "attempts/", "page-2" ->
        {:ok, %{keys: [missing], next: nil}}
      end)

      expect(Storage.Mock, :delete, 2, fn key when key in [other_item, missing] -> :ok end)

      assert {{:ok, report}, log} = run()

      assert report == %{
               bucket: :exists,
               foreign: 1,
               leftover: 2,
               deleted: 2,
               kept: 0,
               failed: 0
             }

      assert log =~ "2 leftover object(s) removed"
      assert log =~ "1 unknown key(s) left alone"
    end

    test "com mais de 10 sobras, não apaga nenhuma e registra no log; com 10, apaga" do
      keys = for id <- 1..11, do: "attempts/2026-11/T01-001/#{900_000 + id}.flac"
      expect(Storage.Mock, :list, fn "attempts/", nil -> {:ok, %{keys: keys, next: nil}} end)

      assert {{:ok, %{leftover: 11, refused: true}}, log} = run()
      assert log =~ "has 11 objects without an attempt, more than 10, so none was removed"

      expect(Storage.Mock, :list, fn "attempts/", nil -> {:ok, %{keys: tl(keys), next: nil}} end)
      expect(Storage.Mock, :delete, 10, fn _key -> :ok end)

      assert {{:ok, %{leftover: 10, deleted: 10}}, _log} = run()
    end

    test "a quebra de linha no fim e o número gigante ficam fora do padrão, só contados, sem derrubar a subida" do
      largest = "attempts/2026-11/T01-001/999999999999999999.flac"

      expect(Storage.Mock, :list, fn "attempts/", nil ->
        {:ok,
         %{
           keys: [
             "attempts/2026-11/T01-001/7.flac\n",
             "attempts/2026-11/T01-001/12345678901234567890.flac",
             largest
           ],
           next: nil
         }}
      end)

      expect(Storage.Mock, :delete, fn ^largest -> :ok end)

      assert {{:ok, %{foreign: 2, leftover: 1, deleted: 1, failed: 0}}, _log} = run()
    end

    test "uma sobra que não sai fica para a próxima subida" do
      expect(Storage.Mock, :list, fn "attempts/", nil ->
        {:ok, %{keys: ["attempts/2026-11/T01-001/900001.flac"], next: nil}}
      end)

      expect(Storage.Mock, :delete, fn _key -> {:error, {:status, 500}} end)

      assert {{:ok, %{deleted: 0, failed: 1}}, log} = run()
      assert log =~ "1 left for the next start"
    end

    test "a listagem que falha vai para o log, e a subida continua" do
      expect(Storage.Mock, :list, fn "attempts/", nil -> {:error, :out_of_contract} end)

      assert {{:error, {:list, :out_of_contract}}, log} = run()
      assert log =~ "failed ({:list, :out_of_contract})"
    end
  end
end
