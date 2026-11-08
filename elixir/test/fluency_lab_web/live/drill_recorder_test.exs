defmodule FluencyLabWeb.DrillRecorderTest do
  @moduledoc """
  A tela com a gravação (`input_mode` `:audio`), sem navegador: o que o gancho `Recorder` recebe do servidor e
  o caminho do upload até a transcrição e o S3, com o `Speech`, o `Judge` e o `Storage` no Mox. O áudio vem
  das fixtures do contrato, todas sintéticas.

  O que só o navegador faz (o microfone, o AudioWorklet, o FLAC, ouvir e a contagem regressiva) fica para o
  teste manual no Chrome (`elixir/README.md`, "A tela do drill").
  """
  use FluencyLabWeb.ConnCase, async: false

  import FluencyLab.AttemptsFixtures, only: [loaded_pack: 0, voiced: 3]
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import FluencyLabWeb.DrillLiveHelpers
  import Mox
  import Phoenix.LiveViewTest

  alias FluencyLab.Audio
  alias FluencyLab.Content
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Status
  alias FluencyLab.Speech
  alias FluencyLab.SpeechContract
  alias FluencyLab.Storage

  # O teto do serviço de transcrição, que é também o do upload (data/contracts/speech/v1.json, "limits").
  @body_max_bytes SpeechContract.load()["limits"]["body_max_bytes"]

  setup :verify_on_exit!

  setup do
    assert {:ok, %{status: :loaded}} =
             Content.load_pack(write_pack(packs_root(), pack(), rich_content()))

    judge_pack = loaded_pack()
    stub_judge()

    stub(Judge.Mock, :health, fn ->
      {:ok,
       %Status{
         status: :ok,
         pack_version: judge_pack.version,
         content_sha256: judge_pack.content_sha256,
         judge_code_sha256: "c",
         problems: []
       }}
    end)

    previous = Application.fetch_env!(:fluency_lab, Speech)
    Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
    on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
    stub(Speech.Mock, :input_mode, fn -> :audio end)
    stub(Storage.Mock, :put, fn _key, _flac -> :ok end)

    :ok
  end

  defp upload(view, name, content, type \\ "audio/flac") do
    view
    |> file_input("#audio-upload", :audio, [%{name: name, content: content, type: type}])
    |> render_upload(name)
  end

  # O Send: o upload e, depois, o resultado do envio, que roda fora da tela.
  defp send_recording(view, flac \\ SpeechContract.fixture("silence-1500ms.flac")) do
    upload(view, "answer.flac", flac)
    render_async(view)
  end

  defp recorder_id(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("[phx-hook=Recorder]")
    |> LazyHTML.attribute("id")
    |> hd()
  end

  describe "o gravador" do
    test "na primeira resposta, em HTML puro, ainda não existe", %{conn: conn} do
      html = conn |> get(~p"/drill") |> html_response(200)

      assert html =~ "Eu preciso dormir."
      refute html =~ "phx-hook=\"Recorder\""
      refute html =~ "<form"
    end

    test "conectado, traz o botão, os limites e todos os textos, sem o campo digitado", %{
      conn: conn
    } do
      html = conn |> open() |> render()
      doc = LazyHTML.from_fragment(html)
      recorder = LazyHTML.query(doc, "[phx-hook=Recorder]")

      assert LazyHTML.attribute(recorder, "phx-update") == ["ignore"]
      assert LazyHTML.attribute(recorder, "data-limit-ms") == ["60000"]
      assert LazyHTML.attribute(recorder, "data-countdown-ms") == ["10000"]

      for action <- ~w(record stop listen discard send) do
        assert has_one?(doc, "[phx-hook=Recorder] [data-action=#{action}]"), action
      end

      for error <- ~w(insecure denied no_device busy unsupported empty silent encode) do
        assert has_one?(doc, "[phx-hook=Recorder] [data-error=#{error}][hidden]"), error
      end

      assert text_of(html, "[data-error=encode]") ==
               "This recording couldn't be prepared. Send it again or record it again."

      assert text_of(html, "[data-show='idle starting']") =~ "Tap to record"
      assert text_of(html, "[data-show=recording]") =~ "Tap to stop"

      assert LazyHTML.attribute(LazyHTML.query(doc, "[data-recorded]"), "data-template") ==
               ["%{time} recorded"]

      # O upload fica fora do gancho, para o LiveView atualizar o campo durante o envio.
      assert has_one?(
               doc,
               "form#audio-upload[phx-change=check_audio] input[type=file][name=audio]"
             )

      refute has_one?(doc, "[phx-hook=Recorder] form")
      refute has_one?(doc, "#send-progress")

      refute html =~ ~s(name="answer")
      refute html =~ "Typing exists only in development"
    end

    test "no passo 3, que não grava, não aparece", %{conn: conn} do
      view = open(conn)
      expect_transcription("wrong", 2)

      send_recording(view)
      send_recording(view)

      refute has_element?(view, "[phx-hook=Recorder]")
    end
  end

  describe "o id do gravador" do
    test "uma reconexão, que monta a tela de novo, tem o mesmo id: a gravação não se perde", %{
      conn: conn
    } do
      first = recorder_id(open(conn))

      assert first == "recorder-T01-001-0"
      assert recorder_id(open(conn)) == first
    end

    test "o id muda com a tentativa gravada, e a tela reaberta chega ao mesmo id", %{conn: conn} do
      view = open(conn)
      before = recorder_id(view)

      expect_transcription("wrong", 1)
      send_recording(view)

      after_attempt = recorder_id(view)
      assert after_attempt != before
      assert recorder_id(open(conn)) == after_attempt
    end
  end

  describe "o upload" do
    test "o FLAC chega inteiro ao Speech, como o gancho o mandou", %{conn: conn} do
      flac = SpeechContract.fixture("silence-1500ms.flac")

      expect(Speech.Mock, :transcribe, fn {:audio, %Audio{} = audio} ->
        assert audio.flac == flac
        assert audio.duration_ms == 1500
        {:error, {:unavailable, :timeout}}
      end)

      view = open(conn)
      send_recording(view, flac)

      assert text_of(render(view), "#drill-error") =~ "This answer couldn't be transcribed"
      assert_push_event(view, "recorder:failed", %{})
      assert attempts() == []
    end

    test "a tentativa e o FLAC entram juntos, na chave dela", %{conn: conn} do
      flac = SpeechContract.fixture("silence-1500ms.flac")
      test = self()
      expect_transcription("wrong", 1)

      expect(Storage.Mock, :put, fn key, ^flac ->
        send(test, {:put, key})
        :ok
      end)

      view = open(conn)
      send_recording(view, flac)

      assert [attempt] = attempts()
      assert_received {:put, key}

      assert key ==
               "attempts/#{Calendar.strftime(attempt.practiced_on, "%Y-%m")}/T01-001/#{attempt.id}.flac"

      assert has_element?(view, "#pt-button")
    end

    test "o S3 fora do ar: nada fica, e o gancho volta ao Send", %{conn: conn} do
      expect_transcription("wrong", 1)
      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:unavailable, :econnrefused}} end)
      stub(Storage.Mock, :delete, fn _key -> {:error, {:unavailable, :econnrefused}} end)

      view = open(conn)
      before = recorder_id(view)

      ExUnit.CaptureLog.capture_log(fn -> send_recording(view) end)

      assert text_of(render(view), "#drill-error") =~ "This attempt couldn't be saved"
      assert_push_event(view, "recorder:failed", %{})
      assert recorder_id(view) == before
      assert attempts() == []
    end

    test "o S3 sem o bucket: a mensagem própria, sem pedir para tentar de novo", %{conn: conn} do
      expect_transcription("wrong", 1)
      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:status, 404}} end)

      view = open(conn)
      send_recording(view)

      assert text_of(render(view), "#drill-error") ==
               "Recordings can't be saved right now: their storage isn't ready. Nothing was saved."

      assert_push_event(view, "recorder:failed", %{})
      assert attempts() == []
    end

    test "num erro, a sessão e o gancho ficam, e o envio seguinte funciona", %{conn: conn} do
      view = open(conn)
      before = recorder_id(view)

      stub(Speech.Mock, :transcribe, fn {:audio, _audio} -> {:error, :transcription_failed} end)
      send_recording(view)

      assert_push_event(view, "recorder:failed", %{})
      assert recorder_id(view) == before
      assert render(view) =~ "Eu preciso dormir."

      expect_transcription("wrong", 1)
      send_recording(view)

      refute has_element?(view, "#drill-error")
      assert has_element?(view, "#pt-button")
      assert recorder_id(view) != before
    end

    test "um FLAC sem o número de amostras não chega ao Speech", %{conn: conn} do
      deny(Speech.Mock, :transcribe, 1)
      view = open(conn)

      send_recording(view, SpeechContract.fixture("silence-1500ms-no-length.flac"))

      assert text_of(render(view), "#drill-error") =~ "This recording isn't a valid audio file"
      assert_push_event(view, "recorder:failed", %{})
      assert attempts() == []
    end

    test "o que não é audio/flac é recusado antes de subir", %{conn: conn} do
      deny(Speech.Mock, :transcribe, 1)
      view = open(conn)

      assert {:error, [[_ref, :not_accepted]]} =
               upload(view, "answer.wav", "RIFF", "audio/wav")

      # O que o navegador manda logo depois, pelo phx-change do formulário.
      render_change(view, "check_audio", %{})

      assert text_of(render(view), "#drill-error") =~ "This recording couldn't be sent"
      assert_push_event(view, "recorder:failed", %{})
    end

    test "o tamanho máximo é o teto do serviço para 60 s de FLAC", %{conn: conn} do
      deny(Speech.Mock, :transcribe, 1)
      view = open(conn)

      assert {:error, [[_ref, :too_large]]} =
               upload(view, "answer.flac", :binary.copy(<<0>>, @body_max_bytes + 1))

      render_change(view, "check_audio", %{})
      assert_push_event(view, "recorder:failed", %{})

      # No limite, sobe: quem recusa é a conferência do FLAC.
      upload(view, "answer.flac", :binary.copy(<<0>>, @body_max_bytes))
      assert text_of(render(view), "#drill-error") =~ "This recording isn't a valid audio file"
    end
  end

  describe "a barra do envio" do
    test "o upload com o valor, depois sem número até o resultado, e some", %{conn: conn} do
      test = self()

      expect(Speech.Mock, :transcribe, fn {:audio, audio} ->
        send(test, {:transcribing, self()})
        assert_receive :go, 5_000
        {:ok, voiced("wrong", nil, duration_ms: audio.duration_ms)}
      end)

      view = open(conn)
      flac = SpeechContract.fixture("silence-1500ms.flac")

      input =
        file_input(view, "#audio-upload", :audio, [
          %{name: "a.flac", content: flac, type: "audio/flac"}
        ])

      bar = progress(render_upload(input, "a.flac", 50))
      assert bar["value"] == "50"
      assert bar["aria-label"] == "Checking your answer…"

      render_upload(input, "a.flac", 50)
      assert_receive {:transcribing, task}, 5_000
      bar = progress(render(view))
      refute Map.has_key?(bar, "value")
      assert bar["aria-label"] == "Checking your answer…"

      send(task, :go)
      render_async(view)
      refute has_element?(view, "#send-progress")
      assert has_element?(view, "#pt-button")
    end
  end

  describe "a sessão desatualizada" do
    test "o drill segue, e o gancho volta ao Send, porque o mesmo item pode voltar com o mesmo id",
         %{
           conn: conn
         } do
      stale = open(conn)
      expect_transcription("wrong", 2)

      # Outra aba grava o mesmo item primeiro.
      send_recording(open(conn))
      send_recording(stale)

      assert text_of(render(stale), "#drill-toast") =~ "answered on another screen"
      assert_push_event(stale, "recorder:failed", %{})
      assert length(attempts()) == 1
    end
  end

  describe "Try again" do
    test "conta o descarte, sem áudio; o gancho recomeça sozinho, com o mesmo id", %{conn: conn} do
      deny(Speech.Mock, :transcribe, 1)
      view = open(conn)
      before = recorder_id(view)

      render_hook(view, "discard", %{})

      assert summary().discards == 1
      assert attempts() == []
      assert recorder_id(view) == before
    end
  end

  describe "a gravação fora dos logs (regra 1)" do
    @describetag capture_log: true

    setup do
      level = Logger.level()
      Logger.configure(level: :debug)
      on_exit(fn -> Logger.configure(level: level) end)
    end

    test "uma exceção no meio do envio não leva o FLAC ao log, e a tela volta ao Send", %{
      conn: conn
    } do
      flac = SpeechContract.fixture("sine-440hz-500ms.flac")
      tail = flac |> binary_part(byte_size(flac) - 24, 24) |> Base.encode16()

      stub(Speech.Mock, :transcribe, fn {:audio, audio} ->
        raise "boom with #{Base.encode16(audio.flac)} #{inspect(audio.flac, limit: :infinity)}"
      end)

      view = open(conn)

      log =
        ExUnit.CaptureLog.capture_log([level: :debug], fn ->
          send_recording(view, flac)
          Logger.flush()
        end)

      assert log =~ "the submission of a recording failed"
      assert log =~ "RuntimeError, with the details hidden"
      refute log =~ tail

      # O começo de todo FLAC, "fLaC" e o cabeçalho do STREAMINFO, como o `inspect` o escreveria.
      refute log =~ "102, 76, 97, 67"
      refute log =~ "fLaC"

      assert text_of(render(view), "#drill-error") =~ "This attempt couldn't be saved"
      assert_push_event(view, "recorder:failed", %{})
    end

    test "o processo do envio que cai também devolve o gancho ao Send", %{conn: conn} do
      stub(Speech.Mock, :transcribe, fn {:audio, _audio} -> Process.exit(self(), :kill) end)

      view = open(conn)
      send_recording(view)

      assert text_of(render(view), "#drill-error") =~ "This attempt couldn't be saved"
      assert_push_event(view, "recorder:failed", %{})
    end
  end

  describe "o aviso antes de gravar" do
    test "também vale para a gravação", %{conn: conn} do
      stub(Judge.Mock, :health, fn -> {:error, {:unavailable, :econnrefused}} end)

      assert text_of(render(open(conn)), "#judge-warning") =~ "The judge isn't responding"
    end
  end

  # A transcrição que o Speech devolve `times` vezes: o texto nas duas, do serviço, com a duração do áudio.
  defp expect_transcription(text, times) do
    expect(Speech.Mock, :transcribe, times, fn {:audio, %Audio{} = audio} ->
      {:ok, voiced(text, nil, duration_ms: audio.duration_ms)}
    end)
  end

  # Os atributos da barra do envio.
  defp progress(html) do
    [attributes] =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#send-progress")
      |> LazyHTML.attributes()

    Map.new(attributes)
  end

  defp has_one?(doc, selector), do: doc |> LazyHTML.query(selector) |> Enum.count() == 1
end
