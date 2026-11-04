defmodule FluencyLab.Speech.PrivacyTest do
  @moduledoc """
  A fala do usuário, o áudio e o texto, não sai do cliente num retorno inspecionado nem num log, mesmo se o
  serviço a devolver em todos os campos. A transcrição chega a quem chama, mas não ao `inspect`.
  """
  # O nível do Logger é global, e aqui ele desce a :debug para pegar qualquer log de qualquer camada.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  require Logger

  alias FluencyLab.Audio
  alias FluencyLab.Speech.{HTTP, Transcription}
  alias FluencyLab.SpeechContract

  @plug {Req.Test, __MODULE__}
  @secret "xqzsegredodousuario"

  @ok SpeechContract.examples() |> Enum.find(&(&1["status"] == 200)) |> Map.fetch!("response")

  setup do
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)
  end

  # O áudio também leva a marca: o corpo do pedido é a voz.
  defp audio do
    %Audio{flac: SpeechContract.fixture("silence-1500ms.flac") <> @secret, duration_ms: 1500}
  end

  # Uma transcrição com a fala no texto, na palavra e no nome do modelo.
  defp said(model) do
    %{
      "model" => model,
      "text" => @secret,
      "words" => [%{"word" => @secret, "start_ms" => 0, "end_ms" => 1500}],
      "time_step_ms" => 10
    }
  end

  # O que o serviço faria de pior: repetir a fala em todo campo de cada corpo.
  @echoes [
    {"a fala nas duas transcrições e no nome dos modelos", 200,
     {:merge, %{"display" => :said_in_model, "proof" => :said_in_model}}},
    {"a fala na origem", 200, {:merge, %{"origin" => @secret}}},
    {"a fala nos hashes", 200,
     {:merge,
      %{
        "speech_code_sha256" => @secret,
        "config_sha256" => @secret,
        "audio" => %{"duration_ms" => 1500, "samples_sha256" => @secret}
      }}},
    {"a fala nos tempos", 200,
     {:merge,
      %{
        "timing_ms" => %{
          "decode" => @secret,
          "queue" => 0,
          "display" => 0,
          "proof" => 0,
          "total" => 0,
          @secret => 1
        }
      }}},
    {"a fala numa palavra torta", 200,
     {:merge, %{"display" => %{"model" => "m", "text" => @secret, "words" => [@secret]}}}},
    {"a fala no motivo do áudio", 422, %{"error" => "invalid_audio", "reason" => @secret}},
    {"a fala no esperado e no achado", 422,
     %{
       "error" => "invalid_audio",
       "reason" => "sample_rate",
       "expected" => @secret,
       "found" => @secret
     }},
    {"a fala no roteiro", 422, %{"error" => "invalid_fake_transcript", "reason" => @secret}},
    {"a fala nos problems", 503, %{"error" => "unavailable", "problems" => [@secret]}},
    {"a fala no erro", 500, %{"error" => @secret, "detail" => @secret}},
    {"a fala no corpo grande", 413, %{"error" => "body_too_large", "body_max_bytes" => @secret}}
  ]

  for {name, status, body} <- @echoes do
    test "o serviço devolve: #{name}" do
      body = build(unquote(Macro.escape(body)))

      Req.Test.stub(__MODULE__, fn conn ->
        conn |> Plug.Conn.put_status(unquote(status)) |> Req.Test.json(body)
      end)

      assert_private(fn -> HTTP.transcribe({:audio, audio()}, plug: @plug) end)
    end
  end

  test "a transcrição certa chega a quem chama, mas não ao inspect" do
    Req.Test.stub(__MODULE__, fn conn ->
      Req.Test.json(conn, %{@ok | "display" => said(@secret), "proof" => said(@secret)})
    end)

    result =
      assert_private(fn -> HTTP.transcribe({:audio, audio()}, plug: @plug) end)

    assert {:ok, %Transcription{display: display}} = result
    assert display.text == @secret
    assert hd(display.words).word == @secret
    assert display.model == @secret
  end

  test "o serviço devolve a fala fora de JSON" do
    Req.Test.stub(__MODULE__, &Req.Test.text(&1, @secret))
    assert_private(fn -> HTTP.transcribe({:audio, audio()}, plug: @plug) end)

    Req.Test.stub(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, "{" <> @secret)
    end)

    assert_private(fn -> HTTP.transcribe({:audio, audio()}, plug: @plug) end)
  end

  test "o serviço está fora" do
    Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, :econnrefused))
    assert_private(fn -> HTTP.transcribe({:audio, audio()}, plug: @plug) end)
  end

  test "a entrada que o cliente não aceita volta como erro, sem exceção" do
    assert_private(fn -> HTTP.transcribe({:typed, @secret}, plug: @plug) end)
    assert_private(fn -> HTTP.transcribe({:audio, @secret}, plug: @plug) end)
    assert_private(fn -> HTTP.transcribe(audio(), plug: @plug) end)
  end

  test "o áudio não aparece num inspect" do
    refute inspect(audio(), limit: :infinity, printable_limit: :infinity) =~ @secret
    refute inspect({:audio, audio()}, limit: :infinity, printable_limit: :infinity) =~ @secret
  end

  defp build({:merge, fields}) do
    fields =
      Map.new(fields, fn
        {key, :said_in_model} -> {key, said(@secret)}
        other -> other
      end)

    Map.merge(@ok, fields)
  end

  defp build(body), do: body

  defp assert_private(fun) do
    {result, log} =
      with_log([level: :debug], fn ->
        Logger.debug("sentinela do log")
        result = fun.()
        refute inspect(result, limit: :infinity, printable_limit: :infinity) =~ @secret
        result
      end)

    assert log =~ "sentinela do log"
    refute log =~ @secret
    result
  end
end
