defmodule FluencyLab.Speech.HTTP do
  @moduledoc """
  O cliente HTTP do serviço de transcrição, pelo contrato `data/contracts/speech/v1.json` (docs/07, item 62).
  O último argumento de cada função vai direto ao `Req`, e os testes o usam para trocar o `:plug` ou a
  `:base_url` e para mandar o `X-Fake-Transcript` ao serviço roteirizado.

  O pedido leva só o FLAC, cru no corpo, sem o item nem a resposta esperada: uma pista puxaria a
  transcrição para a forma certa, o contrário do ouvinte exigente (docs/03).

  Como o `FluencyLab.Judge.HTTP`: sem retentativa, nem no `GET`, porque um 503 é um estado do contrato, e
  sem redirecionamento. Os erros só carregam átomos, e o cliente não usa o `Logger`.

  Entra com `SPEECH_URL`, no desenvolvimento e na release (`config/runtime.exs`). Sem ela, o desenvolvimento
  fica com o `Speech.Fake`, e a release com o `Speech.NotConfigured`; os testes usam o falso e o Mox.
  """

  @behaviour FluencyLab.Speech

  alias FluencyLab.Audio
  alias FluencyLab.Speech
  alias FluencyLab.Speech.{Status, Transcription}

  # Os números estão explicados no elixir/README.md, "Speech". São estimativas, a medir no Dell (fatia 5).
  @connect_timeout 500
  @health_timeout 500
  @transcribe_base_timeout 3_000

  # Átomos conhecidos em compilação: um motivo novo vindo da rede vira erro, nunca um átomo novo.
  @invalid_audio Map.new(
                   ~w(not_flac sample_rate channels bits_per_sample unknown_length corrupt md5_mismatch)a,
                   &{Atom.to_string(&1), &1}
                 )
  @invalid_fake_transcript Map.new(
                             ~w(missing not_base64url not_json fields)a,
                             &{Atom.to_string(&1), &1}
                           )

  @impl true
  def input_mode, do: :audio

  @impl true
  def transcribe(input, options \\ [])

  def transcribe({:audio, %Audio{flac: flac, duration_ms: duration}}, options)
      when is_binary(flac) and is_integer(duration) and duration >= 0 do
    request_options = [
      method: :post,
      url: "/v1/transcribe",
      body: flac,
      headers: [content_type: "audio/flac"]
    ]

    with {:ok, response} <- request(request_options, transcribe_timeout(duration), options) do
      transcribed(response, duration)
    end
  end

  # Uma cláusula para o resto, e não um FunctionClauseError, porque o relatório dele traz os argumentos.
  def transcribe(_input, _options), do: {:error, :invalid_input}

  @impl true
  def health(options \\ []) do
    with {:ok, response} <- request([method: :get, url: "/v1/health"], @health_timeout, options) do
      case {response.status, Status.from_json(response.body)} do
        {200, {:ok, %Status{status: :ok} = status}} ->
          check_origin(status)

        {503, {:ok, %Status{status: state} = status}} when state in [:loading, :unavailable] ->
          {:error, {:not_ready, status}}

        _ ->
          {:error, :out_of_contract}
      end
    end
  end

  @doc """
  O tempo de espera da transcrição, em ms, para um áudio de `duration_ms`: 3 s mais metade da duração
  (7 s de fala dão 6,5 s; 60 s dão 33 s). É a estimativa do elixir/README.md, "Speech".
  """
  @spec transcribe_timeout(non_neg_integer()) :: pos_integer()
  def transcribe_timeout(duration_ms), do: @transcribe_base_timeout + div(duration_ms, 2)

  defp request(request_options, receive_timeout, options) do
    [
      base_url: Application.fetch_env!(:fluency_lab, __MODULE__)[:base_url],
      retry: false,
      redirect: false,
      connect_options: [timeout: @connect_timeout],
      receive_timeout: receive_timeout
    ]
    |> Req.new()
    |> Req.merge(request_options)
    |> Req.merge(options)
    |> Req.request()
    |> case do
      {:ok, %Req.Response{} = response} -> {:ok, response}
      {:error, %Req.TransportError{reason: reason}} -> {:error, {:unavailable, reason}}
      # A exceção pode citar o corpo, como a do JSON torto: ela fica aqui.
      {:error, _exception} -> {:error, :out_of_contract}
    end
  end

  # A duração da resposta é a do áudio enviado: senão, o serviço transcreveu outro arquivo.
  defp transcribed(%Req.Response{status: 200, body: body}, duration) do
    case Transcription.from_json(body) do
      {:ok, %Transcription{audio: %{duration_ms: ^duration}} = transcription} ->
        check_origin(transcription)

      _ ->
        {:error, :out_of_contract}
    end
  end

  defp transcribed(%Req.Response{status: status, body: body}, _duration),
    do: {:error, error(status, body)}

  defp check_origin(%{origin: :fake} = reply) do
    if Speech.fake_allowed?(), do: {:ok, reply}, else: {:error, :fake_speech_refused}
  end

  defp check_origin(%{origin: :local} = reply), do: {:ok, reply}

  defp error(413, %{"error" => "body_too_large", "body_max_bytes" => max})
       when is_integer(max),
       do: :body_too_large

  defp error(415, %{"error" => "unsupported_media_type", "expected" => "audio/flac"}),
    do: :unsupported_media_type

  defp error(503, %{"error" => "loading"}), do: {:not_ready, :loading}

  defp error(503, %{"error" => "unavailable", "problems" => [_ | _] = problems}) do
    if Enum.all?(problems, &is_binary/1), do: {:not_ready, :unavailable}, else: :out_of_contract
  end

  defp error(422, %{"error" => "invalid_audio", "reason" => reason}),
    do: reason_of(:invalid_audio, @invalid_audio, reason)

  defp error(422, %{"error" => "invalid_fake_transcript", "reason" => reason}),
    do: reason_of(:invalid_fake_transcript, @invalid_fake_transcript, reason)

  defp error(422, %{
         "error" => "audio_too_long",
         "duration_ms" => duration,
         "max_duration_ms" => max
       })
       when is_integer(duration) and is_integer(max),
       do: :audio_too_long

  defp error(500, %{"error" => "transcription_failed"}), do: :transcription_failed
  defp error(_status, _body), do: :out_of_contract

  defp reason_of(tag, reasons, reason) do
    case Map.fetch(reasons, reason) do
      {:ok, reason} -> {tag, reason}
      :error -> :out_of_contract
    end
  end
end
