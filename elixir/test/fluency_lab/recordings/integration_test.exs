defmodule FluencyLab.Recordings.IntegrationTest do
  @moduledoc """
  A tentativa e o áudio juntos, e a subida, contra o VersityGW de testes (`FluencyLab.S3Integration`). A
  transcrição e o julgamento ficam no Mox: aqui interessa o S3 de verdade.
  """
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.AttemptsFixtures, only: [voiced: 3]
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import FluencyLab.RecordingsFixtures
  import FluencyLab.S3Integration, only: [object: 1]
  import Mox

  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Recordings
  alias FluencyLab.Recordings.Startup
  alias FluencyLab.Speech
  alias FluencyLab.Storage.S3

  @moduletag :integration

  setup :verify_on_exit!
  setup {FluencyLab.S3Integration, :real_s3_with_own_bucket}

  setup do
    previous = Application.fetch_env!(:fluency_lab, Speech)
    Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
    on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
    stub_judge()

    stub(Speech.Mock, :transcribe, fn {:audio, audio} ->
      {:ok, voiced("wrong", nil, duration_ms: audio.duration_ms)}
    end)

    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), pack(), rich_content()))
    :ok
  end

  test "o envio guarda o FLAC na chave da tentativa, com o hash que ela grava" do
    audio = audio("integração")
    assert {:ok, session} = Drills.next_session()
    assert {:ok, _next} = Drills.submit(session, {:audio, audio})

    assert [attempt] = attempts()
    assert {:ok, key} = Recordings.key(attempt)
    assert {:ok, flac} = object(key)
    assert flac == audio.flac
    assert attempt.audio_sha256 == sha256_of(flac)
  end

  test "com o S3 fora do ar, nada fica, e a mesma sessão envia depois" do
    previous = Application.fetch_env!(:fluency_lab, S3)
    Application.put_env(:fluency_lab, S3, Keyword.put(previous, :url, "http://127.0.0.1:1"))
    assert {:ok, session} = Drills.next_session()

    capture_log(fn ->
      assert {:error, {:record, {:storage, {:unavailable, :econnrefused}}}} =
               Drills.submit(session, {:audio, audio()})
    end)

    assert attempts() == []

    Application.put_env(:fluency_lab, S3, previous)
    assert {:ok, _next} = Drills.submit(session, {:audio, audio()})
    assert [_attempt] = attempts()
  end

  test "a subida: o bucket que já existe, a sobra apagada e o objeto com dona intocado" do
    audio = audio("dona")
    assert {:ok, session} = Drills.next_session()
    assert {:ok, _next} = Drills.submit(session, {:audio, audio})
    [attempt] = attempts()
    {:ok, owned} = Recordings.key(attempt)

    leftover = "attempts/2026-01/T01-001/#{attempt.id + 1}.flac"
    foreign = "attempts/notes.txt"
    assert S3.put(leftover, "sobra") == :ok
    assert S3.put(foreign, "?") == :ok

    {result, _log} = with_log(fn -> Startup.run() end)

    assert {:ok, %{bucket: :exists, leftover: 1, deleted: 1, foreign: 1}} = result
    assert object(leftover) == {:error, 404}
    assert object(owned) == {:ok, audio.flac}
    assert object(foreign) == {:ok, "?"}
  end
end
