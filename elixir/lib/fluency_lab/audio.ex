defmodule FluencyLab.Audio do
  @moduledoc """
  Uma gravação pronta para o `FluencyLab.Speech`: o FLAC da tentativa, 16 kHz, mono e 16 bits (docs/05), e a
  duração, em ms inteiros, arredondada para baixo, como o serviço a calcula
  (`data/contracts/speech/v1.json`). A duração serve ao tempo de espera da transcrição.

  Nesta fatia, só embrulha o FLAC pronto. A codificação, a partir do que o navegador grava, vem na fatia 2a
  (docs/07, item 62).

  O FLAC é a voz do usuário (regra 1): fica fora do `inspect`, e nenhum erro daqui o carrega.
  """

  @derive {Inspect, only: [:duration_ms]}
  @enforce_keys [:flac, :duration_ms]
  defstruct @enforce_keys

  @type t :: %__MODULE__{flac: binary(), duration_ms: non_neg_integer()}

  @doc """
  Lê a duração do STREAMINFO, o primeiro bloco de todo FLAC. Sem a taxa de amostragem ou sem o número de
  amostras declarado, a duração não sai, e o serviço também recusaria: `{:error, :invalid_audio}`. O resto
  do formato (taxa, canais, bits, MD5) quem confere é o serviço.
  """
  @spec from_flac(binary()) :: {:ok, t()} | {:error, :invalid_audio}
  def from_flac(
        <<"fLaC", _last::1, 0::7, 34::24, _min_block::16, _max_block::16, _min_frame::24,
          _max_frame::24, rate::20, _channels::3, _bits::5, samples::36, _md5::binary-size(16),
          _frames::binary>> = flac
      )
      when rate > 0 and samples > 0 do
    {:ok, %__MODULE__{flac: flac, duration_ms: div(samples * 1000, rate)}}
  end

  def from_flac(_flac), do: {:error, :invalid_audio}
end
