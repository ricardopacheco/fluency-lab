defmodule FluencyLab.Attempts.Words do
  @moduledoc """
  As palavras de uma transcrição na tentativa: `[%FluencyLab.Speech.Word{}]` no Elixir, e no banco um array
  JSON de `{"word", "start_ms", "end_ms"}`, o mesmo formato do contrato `data/contracts/speech/v1.json`. Os
  tempos são brutos, e as pausas se calculam na leitura (docs/07, item 62).

  `nil` é a transcrição sem tempos, a do texto digitado; `[]` é a transcrição vazia, que tem.
  """
  use Ecto.Type

  alias FluencyLab.Speech.Word

  @impl true
  def type, do: {:array, :map}

  @impl true
  def cast(words) when is_list(words) do
    if Enum.all?(words, &word?/1), do: {:ok, words}, else: :error
  end

  def cast(_words), do: :error

  @impl true
  def dump(words) when is_list(words) do
    if Enum.all?(words, &word?/1) do
      {:ok,
       Enum.map(words, &%{"word" => &1.word, "start_ms" => &1.start_ms, "end_ms" => &1.end_ms})}
    else
      :error
    end
  end

  def dump(_words), do: :error

  @impl true
  def load(rows) when is_list(rows) do
    Enum.reduce_while(rows, {:ok, []}, fn
      %{"word" => word, "start_ms" => start, "end_ms" => stop}, {:ok, acc}
      when is_binary(word) and is_integer(start) and is_integer(stop) ->
        {:cont, {:ok, [%Word{word: word, start_ms: start, end_ms: stop} | acc]}}

      _row, _acc ->
        {:halt, :error}
    end)
    |> case do
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      :error -> :error
    end
  end

  def load(_rows), do: :error

  defp word?(%Word{word: word, start_ms: start, end_ms: stop}),
    do: is_binary(word) and is_integer(start) and is_integer(stop)

  defp word?(_value), do: false
end
