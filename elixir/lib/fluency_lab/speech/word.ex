defmodule FluencyLab.Speech.Word do
  @moduledoc """
  Uma palavra transcrita, como o modelo a escreveu, com a pontuação colada, e o tempo dela no áudio, em ms
  desde o começo. Os tempos são brutos: as pausas se calculam a partir deles (docs/07, item 62).

  A palavra é a fala do usuário e fica fora do `inspect`. Os tempos ficam.
  """

  @derive {Inspect, only: [:start_ms, :end_ms]}
  @enforce_keys [:word, :start_ms, :end_ms]
  defstruct @enforce_keys

  @type t :: %__MODULE__{word: String.t(), start_ms: non_neg_integer(), end_ms: non_neg_integer()}

  @doc false
  # Uma palavra é um texto não vazio e sem espaço, com 0 ≤ start_ms ≤ end_ms (`words` no contrato).
  def from_json(%{"word" => word, "start_ms" => start, "end_ms" => stop})
      when is_binary(word) and is_integer(start) and is_integer(stop) and 0 <= start and
             start <= stop do
    if Regex.match?(~r/^\S+$/u, word),
      do: {:ok, %__MODULE__{word: word, start_ms: start, end_ms: stop}},
      else: :error
  end

  def from_json(_), do: :error
end
