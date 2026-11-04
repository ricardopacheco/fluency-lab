defmodule FluencyLab.Speech.Transcript do
  @moduledoc """
  Uma das duas transcrições de um envio (`transcription` no contrato): `model`, o modelo que a fez; `text`,
  as palavras juntadas por um espaço, vazio sem palavras; `words`, cada palavra com o tempo dela
  (`FluencyLab.Speech.Word`); e `time_step_ms`, a resolução desses tempos no modelo.

  O texto digitado do `Speech.Fake` não tem palavras nem tempos: `words` e `time_step_ms` ficam `nil`.

  O texto e as palavras são a fala do usuário. O nome do modelo vem do serviço como texto livre, e um
  serviço com defeito poderia pôr a fala nele. Por isso, só `time_step_ms` aparece num `inspect`.
  """

  alias FluencyLab.Speech.Word

  @derive {Inspect, only: [:time_step_ms]}
  @enforce_keys [:model, :text]
  defstruct [:model, :text, :words, :time_step_ms]

  @type t :: %__MODULE__{
          model: String.t(),
          text: String.t(),
          words: [Word.t()] | nil,
          time_step_ms: pos_integer() | nil
        }

  @doc false
  # A regra das palavras (`words` no contrato): em ordem, sem sobreposição, dentro da duração do áudio, e o
  # texto é sempre as palavras juntadas por um espaço.
  def from_json(
        %{"model" => model, "text" => text, "words" => words, "time_step_ms" => step},
        duration_ms
      )
      when is_binary(model) and model != "" and is_binary(text) and is_integer(step) and step > 0 do
    with {:ok, words} <- words(words, duration_ms),
         true <- text == Enum.map_join(words, " ", & &1.word) do
      {:ok, %__MODULE__{model: model, text: text, words: words, time_step_ms: step}}
    else
      _ -> :error
    end
  end

  def from_json(_json, _duration_ms), do: :error

  defp words(words, duration_ms) when is_list(words) do
    words
    |> Enum.reduce_while({:ok, [], 0}, fn json, {:ok, acc, earliest} ->
      case Word.from_json(json) do
        {:ok, %Word{start_ms: start, end_ms: stop} = word}
        when start >= earliest and stop <= duration_ms ->
          {:cont, {:ok, [word | acc], stop}}

        _ ->
          {:halt, :error}
      end
    end)
    |> case do
      {:ok, acc, _end} -> {:ok, Enum.reverse(acc)}
      :error -> :error
    end
  end

  defp words(_words, _duration_ms), do: :error
end
