defmodule FluencyLab.Speech.IntegrationTest do
  @moduledoc """
  Os pedidos do contrato contra o serviço de transcrição roteirizado (`SPEECH_ENGINE=scripted`), em
  `SPEECH_URL`; por padrão, `http://127.0.0.1:5002`. Ele fica sempre pronto, então só rodam os exemplos do
  estado `ready`: os outros (carregando, indisponível e falhando) ficam nos testes com `plug`.

  O áudio é o das fixtures do contrato, todas sintéticas, e o texto vai no `X-Fake-Transcript`. O serviço
  confere e decodifica o áudio de verdade, então a duração e o `samples_sha256` são os do arquivo.
  """
  use ExUnit.Case, async: false

  alias FluencyLab.Speech.{HTTP, Status, Transcription}
  alias FluencyLab.SpeechContract

  @moduletag :integration

  setup_all do
    assert {:ok, %Status{status: :ok, origin: :fake}} = HTTP.health(),
           "o serviço em SPEECH_URL não é o roteirizado, pronto"

    :ok
  end

  for example <- SpeechContract.examples(), example["state"] == "ready" do
    test "exemplo: #{example["name"]}" do
      example = unquote(Macro.escape(example))

      result = SpeechContract.call(example, forward_if_needed(example))

      assert SpeechContract.mask(result) == SpeechContract.expected(example)
    end
  end

  test "a transcrição volta com a origem, os hashes e os tempos de cada etapa" do
    audio = SpeechContract.audio!()
    header = SpeechContract.fake_header("She works at home.", "She work at home.")

    assert {:ok, %Transcription{} = transcription} =
             HTTP.transcribe({:audio, audio}, headers: [{"x-fake-transcript", header}])

    assert transcription.origin == :fake
    assert transcription.audio.duration_ms == audio.duration_ms
    assert Transcription.sha256?(transcription.speech_code_sha256)
    assert Transcription.sha256?(transcription.config_sha256)
    assert transcription.timing_ms |> Map.values() |> Enum.all?(&(&1 >= 0))
    assert transcription.display.model != transcription.proof.model
  end

  test "uma conexão parada além do keep-alive do uvicorn (5 s) não vira erro" do
    assert {:ok, %Status{}} = HTTP.health()
    Process.sleep(6_000)
    assert {:ok, %Status{}} = HTTP.health()
  end

  # O cliente sempre manda audio/flac. O exemplo com outro tipo vai ao serviço como está, por um plug, e o
  # que volta passa pelo cliente como qualquer resposta.
  defp forward_if_needed(example) do
    if SpeechContract.client_can_send?(example) do
      []
    else
      [plug: fn conn -> forward(conn, example) end]
    end
  end

  defp forward(conn, example) do
    header = SpeechContract.fake_header(example)

    response =
      Req.post!(
        url: Application.fetch_env!(:fluency_lab, HTTP)[:base_url] <> example["path"],
        body: SpeechContract.body(example),
        headers:
          [content_type: example["request"]["content_type"]] ++
            if(header, do: [{"x-fake-transcript", header}], else: []),
        retry: false,
        decode_body: false
      )

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(response.status, response.body)
  end
end
