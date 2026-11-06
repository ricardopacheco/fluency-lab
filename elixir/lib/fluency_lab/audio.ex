defmodule FluencyLab.Audio do
  @moduledoc """
  Uma gravação da tentativa: o FLAC que o gancho `Recorder` faz no navegador, 16 kHz, mono e 16 bits
  (docs/05, "Captura de áudio"), conferido pelo cabeçalho antes de ir ao `FluencyLab.Speech` e ao S3.

    * `flac`: os bytes, como chegaram;
    * `duration_ms`: a duração, em ms inteiros, arredondada para baixo, como o serviço a calcula
      (`data/contracts/speech/v1.json`). Serve ao tempo de espera da transcrição e à tentativa;
    * `sha256`: o hash dos bytes, em hexadecimal minúsculo, que a tentativa grava em `audio_sha256`.

  ## O que se confere aqui

  O Elixir não decodifica FLAC: quem confere as amostras e o MD5 delas é o serviço de transcrição. Aqui se
  lê o STREAMINFO, o primeiro bloco de todo FLAC, e se recusa o que o serviço também recusaria, antes de
  qualquer pedido: a taxa, os canais, os bits, o número de amostras e a duração. Além disso, o MD5 precisa
  existir, porque o serviço só confere um MD5 que não seja zero (docs/08, "A voz na tentativa"), e sem a
  conferência a gravação poderia chegar corrompida ao S3.

  ## Os limites

  A gravação do drill vai até 60 s (docs/03, "Gravação"; usuário, 2026-11-03), e o maior FLAC dela segue a
  fórmula do contrato da transcrição: `max_duration_ms × 34 + 64 KiB`, o FLAC no pior caso, com as amostras
  cruas, mais os cabeçalhos. Os dois valores ficam só aqui, e um teste os prende ao contrato.

  O FLAC é a voz do usuário (regra 1): fica fora do `inspect`, e nenhum erro daqui o carrega.
  """

  @derive {Inspect, only: [:duration_ms]}
  @enforce_keys [:flac, :duration_ms]
  defstruct [:flac, :duration_ms, :sha256]

  @type t :: %__MODULE__{
          flac: binary(),
          duration_ms: non_neg_integer(),
          sha256: String.t() | nil
        }

  @typedoc """
  Por que o FLAC foi recusado. Os nomes são os de `values.invalid_audio` do contrato, quando existem lá:
  `:not_flac`, `:sample_rate`, `:channels`, `:bits_per_sample` e `:unknown_length`. Os outros são daqui:
  `:md5_missing`, o MD5 zerado; `:too_long`, acima de `max_duration_ms/0`; e `:too_large`, acima de
  `max_flac_bytes/0`.
  """
  @type invalid ::
          :not_flac
          | :sample_rate
          | :channels
          | :bits_per_sample
          | :unknown_length
          | :md5_missing
          | :too_long
          | :too_large

  @sample_rate 16_000
  @max_duration_ms 60_000
  @max_flac_bytes @max_duration_ms * 34 + 65_536

  @doc "A duração máxima de uma gravação do drill, em ms: 60 s."
  @spec max_duration_ms() :: pos_integer()
  def max_duration_ms, do: @max_duration_ms

  @doc "O maior FLAC de uma gravação no limite, em bytes: 2.105.536. É também o teto do upload."
  @spec max_flac_bytes() :: pos_integer()
  def max_flac_bytes, do: @max_flac_bytes

  @doc """
  Confere o STREAMINFO e devolve `{:ok, %Audio{}}`, com a duração e o hash, ou
  `{:error, {:invalid_audio, motivo}}` (veja `t:invalid/0`).
  """
  @spec from_flac(binary()) :: {:ok, t()} | {:error, {:invalid_audio, invalid()}}
  def from_flac(flac) when is_binary(flac) and byte_size(flac) > @max_flac_bytes,
    do: invalid(:too_large)

  def from_flac(
        <<"fLaC", _last::1, 0::7, 34::24, _min_block::16, _max_block::16, _min_frame::24,
          _max_frame::24, rate::20, channels_minus_one::3, bits_minus_one::5, samples::36,
          md5::binary-size(16), _frames::binary>> = flac
      ) do
    cond do
      rate != @sample_rate -> invalid(:sample_rate)
      channels_minus_one != 0 -> invalid(:channels)
      bits_minus_one != 15 -> invalid(:bits_per_sample)
      samples == 0 -> invalid(:unknown_length)
      md5 == <<0::128>> -> invalid(:md5_missing)
      div(samples * 1000, rate) > @max_duration_ms -> invalid(:too_long)
      true -> {:ok, new(flac, div(samples * 1000, rate))}
    end
  end

  def from_flac(_flac), do: invalid(:not_flac)

  defp new(flac, duration_ms) do
    sha256 = :sha256 |> :crypto.hash(flac) |> Base.encode16(case: :lower)
    %__MODULE__{flac: flac, duration_ms: duration_ms, sha256: sha256}
  end

  defp invalid(reason), do: {:error, {:invalid_audio, reason}}
end
