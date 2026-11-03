defmodule FluencyLabWeb.DrillText do
  @moduledoc """
  O que a tela do drill faz com o texto, sem HTML: o trecho marcado e os links de contração numa frase, e o
  riscado e a troca do passo 3. Nada daqui inventa texto: só parte o que o conteúdo ou o usuário já disseram.
  """

  # Quanto das palavras da resposta precisa estar na fala para o riscado fazer sentido (estimativa do agente).
  # Abaixo disso, as duas frases não têm relação, e riscar tudo pareceria uma correção que não existe.
  @min_shared 0.5

  @type segment :: %{text: String.t(), marked: boolean(), card: String.t() | nil}
  @type change :: {:eq | :del | :ins, String.t()}

  @doc """
  Parte `text` em pedaços, cada um com `marked` (dentro de um trecho apontado pela regra fixa) e `card` (a
  contração que tem ficha). O `span` pode não estar no texto, porque ele conta na resposta sem hesitações:
  nesse caso, a frase fica sem marca (docs/03, "Ouvinte exigente"; `elixir/README.md`, "Judge").
  """
  @spec segments(String.t(), [String.t()], [String.t()]) :: [segment()]
  def segments(text, marked \\ [], contractions \\ []) do
    text
    |> split_marked(marked)
    |> Enum.flat_map(fn {piece, marked?} ->
      piece
      |> split_contractions(contractions)
      |> Enum.map(fn {part, card} -> %{text: part, marked: marked?, card: card} end)
    end)
  end

  @doc """
  O riscado e a troca, palavra por palavra (`List.myers_difference/2`), entre a fala e a resposta. Compara sem
  maiúsculas e sem pontuação, e `:eq` traz a palavra como está na resposta. Devolve `{:ok, mudanças}` ou
  `:unrelated`, quando as frases têm pouco em comum e a tela deve mostrar as duas separadas.
  """
  @spec diff(String.t(), String.t()) :: {:ok, [change()]} | :unrelated
  def diff(said, answer) do
    said_words = String.split(said)
    answer_words = String.split(answer)

    changes =
      said_words
      |> Enum.map(&key/1)
      |> List.myers_difference(Enum.map(answer_words, &key/1))
      |> walk(said_words, answer_words)

    shared = Enum.count(changes, &match?({:eq, _}, &1))

    if answer_words != [] and shared / length(answer_words) >= @min_shared do
      {:ok, changes}
    else
      :unrelated
    end
  end

  @doc "Se as duas frases têm as mesmas palavras, sem contar maiúsculas e pontuação."
  @spec same_words?(String.t(), String.t()) :: boolean()
  def same_words?(one, other), do: keys(one) == keys(other)

  defp keys(text), do: text |> String.split() |> Enum.map(&key/1)

  defp key(word) do
    word
    |> String.downcase()
    |> String.replace("’", "'")
    |> String.replace(~r/[^\p{L}\p{N}']+/u, "")
  end

  defp walk([], _said, _answer), do: []

  defp walk([{:eq, keys} | rest], said, answer) do
    {words, answer} = Enum.split(answer, length(keys))
    Enum.map(words, &{:eq, &1}) ++ walk(rest, Enum.drop(said, length(keys)), answer)
  end

  defp walk([{:del, keys} | rest], said, answer) do
    {words, said} = Enum.split(said, length(keys))
    Enum.map(words, &{:del, &1}) ++ walk(rest, said, answer)
  end

  defp walk([{:ins, keys} | rest], said, answer) do
    {words, answer} = Enum.split(answer, length(keys))
    Enum.map(words, &{:ins, &1}) ++ walk(rest, said, answer)
  end

  defp split_marked(text, marked) do
    case Enum.reject(marked, &(String.trim(&1) == "")) do
      [] ->
        [{text, false}]

      spans ->
        regex = spans |> alternatives(&Regex.escape/1) |> Regex.compile!("iu")
        found = MapSet.new(spans, &String.downcase/1)

        regex
        |> Regex.split(text, include_captures: true, trim: true)
        |> Enum.map(&{&1, MapSet.member?(found, String.downcase(&1))})
    end
  end

  defp split_contractions(text, []), do: [{text, nil}]

  defp split_contractions(text, contractions) do
    by_form = Map.new(contractions, &{form(&1), &1})

    body = alternatives(contractions, &(&1 |> Regex.escape() |> String.replace("'", "['’]")))
    regex = Regex.compile!("(?<![\\p{L}'’])(?:#{body})(?![\\p{L}'’])", "iu")

    regex
    |> Regex.split(text, include_captures: true, trim: true)
    |> Enum.map(&{&1, by_form[form(&1)]})
  end

  # A mais longa primeiro, para I'd've não virar I'd.
  defp alternatives(terms, escape) do
    terms
    |> Enum.sort_by(&String.length/1, :desc)
    |> Enum.map_join("|", escape)
  end

  defp form(text), do: text |> String.downcase() |> String.replace("’", "'")
end
