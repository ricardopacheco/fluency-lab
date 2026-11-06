defmodule FluencyLab.Speech.Transcription do
  @moduledoc """
  O que `FluencyLab.Speech` devolve (`transcribed` no contrato `data/contracts/speech/v1.json`):

    * `origin`: `:local`, os modelos na rede de casa, ou `:fake`, o falso;
    * `display` e `proof`: as duas transcrições, a que aparece na tela e a que confere se a primeira não
      "corrigiu" o usuário (docs/05), cada uma um `FluencyLab.Speech.Transcript`, com o modelo e as
      palavras. Uma transcrição vazia é válida: é silêncio ou falha do microfone (docs/03);
    * `audio`: `%{duration_ms, samples_sha256}`, a duração e o hash das amostras, que identifica o áudio
      seja qual for a compressão;
    * `speech_code_sha256` e `config_sha256`: o hash do código e o da configuração do motor;
    * `timing_ms`: `%{decode, queue, display, proof, total}`, o tempo de cada etapa no serviço.

  O que vem só do serviço fica `nil` no texto digitado do `Speech.Fake`. A tentativa grava tudo, menos
  `timing_ms`: a origem, os textos, as palavras, os dois modelos com os hashes do motor e o
  `samples_sha256` (`FluencyLab.Attempts.record_attempt/2`; docs/07, item 62).

  As transcrições são a fala do usuário. Só `origin` aparece num `inspect`.
  """

  alias FluencyLab.Speech.Transcript

  @derive {Inspect, only: [:origin]}
  @enforce_keys [:origin, :display, :proof]
  defstruct [:origin, :display, :proof, :audio, :speech_code_sha256, :config_sha256, :timing_ms]

  @type origin :: :local | :fake

  @type t :: %__MODULE__{
          origin: origin(),
          display: Transcript.t(),
          proof: Transcript.t(),
          audio: %{duration_ms: non_neg_integer(), samples_sha256: String.t()} | nil,
          speech_code_sha256: String.t() | nil,
          config_sha256: String.t() | nil,
          timing_ms:
            %{
              decode: non_neg_integer(),
              queue: non_neg_integer(),
              display: non_neg_integer(),
              proof: non_neg_integer(),
              total: non_neg_integer()
            }
            | nil
        }

  # Átomos conhecidos em compilação: um valor novo vindo da rede vira erro, nunca um átomo novo.
  @origins %{"local" => :local, "fake" => :fake}
  @timing [:decode, :queue, :display, :proof, :total]

  @doc false
  def from_json(%{
        "origin" => origin,
        "speech_code_sha256" => code,
        "config_sha256" => config,
        "audio" => audio,
        "display" => display,
        "proof" => proof,
        "timing_ms" => timing
      }) do
    with {:ok, origin} <- origin(origin),
         true <- sha256?(code) and sha256?(config),
         {:ok, audio} <- audio(audio),
         {:ok, display} <- Transcript.from_json(display, audio.duration_ms),
         {:ok, proof} <- Transcript.from_json(proof, audio.duration_ms),
         {:ok, timing} <- timing(timing) do
      {:ok,
       %__MODULE__{
         origin: origin,
         display: display,
         proof: proof,
         audio: audio,
         speech_code_sha256: code,
         config_sha256: config,
         timing_ms: timing
       }}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  @doc false
  def origin(value), do: Map.fetch(@origins, value)

  @doc false
  # O formato de `speech_code_sha256`, `config_sha256` e `samples_sha256`.
  def sha256?(value) when is_binary(value), do: Regex.match?(~r/^[0-9a-f]{64}$/, value)
  def sha256?(_), do: false

  defp audio(%{"duration_ms" => duration, "samples_sha256" => sha})
       when is_integer(duration) and duration >= 0 do
    if sha256?(sha), do: {:ok, %{duration_ms: duration, samples_sha256: sha}}, else: :error
  end

  defp audio(_), do: :error

  # As chaves de `values.timing_ms`, cada uma um inteiro ≥ 0. Uma chave a mais é compatível e fica de fora.
  defp timing(%{} = json) do
    Enum.reduce_while(@timing, {:ok, %{}}, fn key, {:ok, acc} ->
      case json[Atom.to_string(key)] do
        value when is_integer(value) and value >= 0 -> {:cont, {:ok, Map.put(acc, key, value)}}
        _ -> {:halt, :error}
      end
    end)
  end

  defp timing(_), do: :error
end
