defmodule FluencyLab.SpeechContract do
  @moduledoc """
  O contrato da transcrição (`data/contracts/speech/v1.json`) nos termos do cliente: como cada exemplo se
  chama e o que deve voltar. Serve aos testes com `plug`, aos de `:integration`, contra o serviço roteirizado,
  e aos mocks.

  O áudio vem das fixtures do contrato (`data/contracts/speech/fixtures/`), todas sintéticas, silêncio ou
  senoide, e nunca voz. O texto de cada transcrição vai no cabeçalho `X-Fake-Transcript`, que só o serviço
  roteirizado lê; o cliente nunca o manda sozinho, e os testes o passam nas opções do `Req`.

  As funções não têm cláusula genérica de propósito: um caso novo no contrato as faz falhar.
  """

  alias FluencyLab.Audio
  alias FluencyLab.Speech.{HTTP, Status, Transcript, Transcription, Word}

  @path Path.expand("../../../data/contracts/speech/v1.json", __DIR__)
  @fixtures Path.expand("../../../data/contracts/speech/fixtures", __DIR__)

  def load, do: @path |> File.read!() |> Jason.decode!()
  def examples, do: load()["examples"]

  @doc "Os bytes de uma fixture."
  def fixture(name), do: @fixtures |> Path.join(name) |> File.read!()

  @doc "Um áudio válido: 1,5 s de silêncio."
  def audio!(name \\ "silence-1500ms.flac") do
    {:ok, audio} = name |> fixture() |> Audio.from_flac()
    audio
  end

  @doc """
  O valor do `X-Fake-Transcript`: o JSON `{"display", "proof"}`, em UTF-8 e base64url, sem o `=` do fim.
  """
  def fake_header(display, proof) do
    %{display: display, proof: proof} |> Jason.encode!() |> Base.url_encode64(padding: false)
  end

  @doc "O corpo do pedido de um exemplo, em bytes."
  def body(%{"request" => %{"body" => %{"fixture" => name}}}), do: fixture(name)
  def body(%{"request" => %{"body" => %{"utf8" => text}}}), do: text

  def body(%{"request" => %{"body" => %{"filler_bytes" => bytes}}}),
    do: String.duplicate("x", bytes)

  @doc """
  O `%Audio{}` de um exemplo. O que `Audio.from_flac/1` recusa vai ao serviço como está, com a duração 0:
  só o tempo de espera depende dela, e o serviço recusa esse áudio antes de transcrever. É assim que os
  exemplos de áudio inválido chegam a ele.
  """
  def audio(example) do
    bytes = body(example)

    case Audio.from_flac(bytes) do
      {:ok, audio} -> audio
      {:error, {:invalid_audio, _reason}} -> %Audio{flac: bytes, duration_ms: 0}
    end
  end

  @doc "O `X-Fake-Transcript` do exemplo, já codificado, ou `nil` sem ele."
  def fake_header(%{"request" => %{"fake_transcript" => json}}),
    do: json |> Jason.encode!() |> Base.url_encode64(padding: false)

  def fake_header(%{"request" => %{"fake_transcript_header" => value}}), do: value
  def fake_header(%{"request" => %{}}), do: nil

  @doc "Os pedidos que o cliente consegue montar. Ele sempre manda `audio/flac`."
  def client_can_send?(%{"path" => "/v1/transcribe", "request" => request}),
    do: request["content_type"] == "audio/flac"

  def client_can_send?(%{"path" => "/v1/health"}), do: true

  @doc "Chama o cliente como o exemplo pede, com o `X-Fake-Transcript` nas opções."
  def call(%{"path" => "/v1/transcribe"} = example, options) do
    headers = if header = fake_header(example), do: [{"x-fake-transcript", header}], else: []
    HTTP.transcribe({:audio, audio(example)}, [headers: headers] ++ options)
  end

  def call(%{"path" => "/v1/health"}, options), do: HTTP.health(options)

  @doc "O que o cliente deve devolver, sem os campos voláteis. Compare com `mask/1`."
  def expected(%{"path" => "/v1/transcribe", "status" => 200, "response" => response}) do
    {:ok,
     %Transcription{
       origin: String.to_existing_atom(response["origin"]),
       display: transcript(response["display"]),
       proof: transcript(response["proof"]),
       audio: %{
         duration_ms: response["audio"]["duration_ms"],
         samples_sha256: response["audio"]["samples_sha256"]
       },
       speech_code_sha256: :volatile,
       config_sha256: :volatile,
       timing_ms: :volatile
     }}
  end

  def expected(%{"status" => 413, "response" => %{"error" => "body_too_large"}}),
    do: {:error, :body_too_large}

  def expected(%{"status" => 415, "response" => %{"error" => "unsupported_media_type"}}),
    do: {:error, :unsupported_media_type}

  def expected(%{"path" => "/v1/transcribe", "status" => 503, "response" => %{"error" => state}})
      when state in ["loading", "unavailable"],
      do: {:error, {:not_ready, String.to_existing_atom(state)}}

  def expected(%{"status" => 422, "response" => %{"error" => "invalid_audio", "reason" => r}}),
    do: {:error, {:invalid_audio, String.to_existing_atom(r)}}

  def expected(%{
        "status" => 422,
        "response" => %{"error" => "invalid_fake_transcript", "reason" => reason}
      }),
      do: {:error, {:invalid_fake_transcript, String.to_existing_atom(reason)}}

  def expected(%{"status" => 422, "response" => %{"error" => "audio_too_long"}}),
    do: {:error, :audio_too_long}

  def expected(%{"status" => 500, "response" => %{"error" => "transcription_failed"}}),
    do: {:error, :transcription_failed}

  def expected(%{"path" => "/v1/health", "status" => 200, "response" => response}),
    do: {:ok, status(response)}

  def expected(%{"path" => "/v1/health", "status" => 503, "response" => response}),
    do: {:error, {:not_ready, status(response)}}

  @doc "Tira de um retorno do cliente o que muda com o código e o motor (`volatile` no contrato)."
  def mask({:ok, %Transcription{} = transcription}) do
    {:ok,
     %{
       transcription
       | speech_code_sha256: :volatile,
         config_sha256: :volatile,
         timing_ms: :volatile
     }}
  end

  def mask({:ok, %Status{} = status}), do: {:ok, mask_status(status)}

  def mask({:error, {:not_ready, %Status{} = status}}),
    do: {:error, {:not_ready, mask_status(status)}}

  def mask(other), do: other

  defp mask_status(%Status{} = status) do
    %{
      status
      | speech_code_sha256: :volatile,
        config_sha256: status.config_sha256 && :volatile,
        problems: if(status.problems == [], do: [], else: :volatile)
    }
  end

  defp status(response) do
    %Status{
      status: String.to_existing_atom(response["status"]),
      origin: response["origin"] && String.to_existing_atom(response["origin"]),
      config_sha256: response["config_sha256"] && :volatile,
      models: models(response["models"]),
      speech_code_sha256: :volatile,
      limits: %{
        max_duration_ms: response["limits"]["max_duration_ms"],
        body_max_bytes: response["limits"]["body_max_bytes"]
      },
      problems: if(response["problems"], do: :volatile, else: [])
    }
  end

  defp models(nil), do: nil

  defp models(models) do
    Map.new([:display, :proof], fn key ->
      model = models[Atom.to_string(key)]
      {key, %{model: model["model"], time_step_ms: model["time_step_ms"]}}
    end)
  end

  defp transcript(json) do
    %Transcript{
      model: json["model"],
      text: json["text"],
      words:
        Enum.map(json["words"], fn word ->
          %Word{word: word["word"], start_ms: word["start_ms"], end_ms: word["end_ms"]}
        end),
      time_step_ms: json["time_step_ms"]
    }
  end
end
