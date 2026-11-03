defmodule FluencyLabWeb.DrillText do
  @moduledoc """
  O que a tela do drill faz com o texto, sem HTML: o trecho marcado e os links de contração numa frase, e o
  riscado e a troca do passo 3. Nada daqui inventa texto: só parte o que o conteúdo ou o usuário já disseram.

  Quando compara palavras, segue a regra de "é a mesma frase" de `FluencyLab.Drills.Phrase`.
  """

  alias FluencyLab.Drills.Phrase

  # Quanto das palavras da resposta precisa estar na fala para o riscado fazer sentido (estimativa do agente).
  # Abaixo disso, as duas frases não têm relação, e riscar tudo pareceria uma correção que não existe.
  @min_shared 0.5

  # Os apóstrofos que valem o reto: o Judge troca os curvos antes de procurar (contrato, "hit").
  @apostrophes "['’‘]"

  # Uma hesitação, como o Judge a reconhece (python/fluency/judge/item.py): uh e um soltos, e não umbrella,
  # mum, uh-huh nem um-hum.
  @hesitation "(?<![\\p{L}\\p{N}'’‘-])(?:uh|um)(?![\\p{L}\\p{N}'’‘]|-[\\p{L}\\p{N}])"

  # O que pode haver na fala entre duas palavras do trecho: espaço, pontuação e hesitação.
  @gap "(?:\\s|\\p{P}|#{@hesitation})+"

  @type segment :: %{text: String.t(), marked: boolean(), card: String.t() | nil}
  @type change :: {:eq | :del | :ins, String.t()}

  @doc """
  Parte `text` em pedaços, cada um com `marked` (dentro de um trecho apontado pela regra fixa) e `card` (a
  contração que tem ficha).

  O `span` do Judge não é o texto exato da fala: é a resposta sem hesitações, com o apóstrofo reto e os
  espaços colapsados (contrato, "hit"). Por isso, ele se procura com tolerância: entre as palavras dele, a
  fala pode ter espaço, pontuação e `uh`/`um`; o apóstrofo reto casa com o curvo; e a caixa não importa. O
  que se marca é o trecho da fala como foi dito. Um `span` que nem assim está no texto não marca nada.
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
  O riscado e a troca, palavra por palavra (`List.myers_difference/2`), entre a fala e a resposta. Compara pela
  regra de `FluencyLab.Drills.Phrase`, e `:eq` traz a palavra como está na resposta. Devolve
  `{:ok, mudanças}` ou `:unrelated`, quando as frases têm pouco em comum e a tela deve mostrar as duas
  separadas.

  As palavras da tela são as separadas por espaço, e uma delas pode valer duas na comparação: `well-known` é
  `well known`. Uma palavra só fica igual se todas as partes dela ficam, com as mesmas do outro lado; senão,
  ela é riscada, ou trocada, inteira.
  """
  @spec diff(String.t(), String.t()) :: {:ok, [change()]} | :unrelated
  def diff(said, answer) do
    said_words = String.split(said)
    answer_words = String.split(answer)
    said_keys = keys_by_word(said_words)
    answer_keys = keys_by_word(answer_words)

    changes =
      said_keys
      |> Enum.map(&elem(&1, 0))
      |> List.myers_difference(Enum.map(answer_keys, &elem(&1, 0)))
      |> steps(Enum.map(said_keys, &elem(&1, 1)), Enum.map(answer_keys, &elem(&1, 1)))
      |> to_changes(said_words, answer_words)

    shared = Enum.count(changes, &match?({:eq, _}, &1))

    if answer_words != [] and shared / length(answer_words) >= @min_shared do
      {:ok, changes}
    else
      :unrelated
    end
  end

  @doc "Se as duas frases são a mesma, pela regra de `FluencyLab.Drills.Phrase`."
  @spec same_words?(String.t(), String.t()) :: boolean()
  def same_words?(one, other), do: Phrase.same?(one, other)

  # As chaves de cada palavra da tela, com o índice dela: `well-known` dá duas. Uma palavra só de pontuação,
  # como um travessão solto, entra com a chave vazia, para continuar na frase.
  defp keys_by_word(words) do
    words
    |> Enum.with_index()
    |> Enum.flat_map(fn {word, index} ->
      case Phrase.words(word) do
        [] -> [{"", index}]
        keys -> Enum.map(keys, &{&1, index})
      end
    end)
  end

  # Cada chave vira um passo, com a palavra de onde veio: {:eq, fala, resposta}, {:del, fala} ou {:ins, resposta}.
  defp steps([], _said, _answer), do: []

  defp steps([{:eq, keys} | rest], said, answer) do
    {from_said, said} = Enum.split(said, length(keys))
    {from_answer, answer} = Enum.split(answer, length(keys))
    Enum.zip_with(from_said, from_answer, &{:eq, &1, &2}) ++ steps(rest, said, answer)
  end

  defp steps([{:del, keys} | rest], said, answer) do
    {from_said, said} = Enum.split(said, length(keys))
    Enum.map(from_said, &{:del, &1}) ++ steps(rest, said, answer)
  end

  defp steps([{:ins, keys} | rest], said, answer) do
    {from_answer, answer} = Enum.split(answer, length(keys))
    Enum.map(from_answer, &{:ins, &1}) ++ steps(rest, said, answer)
  end

  # De volta às palavras da tela. Uma palavra com uma parte riscada ou trocada fica inteira riscada ou trocada,
  # e isso passa a quem compartilha uma parte igual com ela. Cada trecho mudado mostra o riscado e então a
  # troca, como no `List.myers_difference/2`, e cada palavra aparece uma vez só.
  defp to_changes(steps, said_words, answer_words) do
    said_out = for {:del, s} <- steps, into: MapSet.new(), do: s
    answer_out = for {:ins, a} <- steps, into: MapSet.new(), do: a
    said_out = spread(for({:eq, s, a} <- steps, do: {s, a}), said_out, answer_out)

    # Depois do `spread`, num :eq, a palavra da fala e a da resposta mudam juntas ou ficam juntas.
    same? = fn step ->
      match?({:eq, _s, _a}, step) and not MapSet.member?(said_out, elem(step, 1))
    end

    said_words = List.to_tuple(said_words)
    answer_words = List.to_tuple(answer_words)

    steps
    |> Enum.chunk_by(same?)
    |> Enum.flat_map(fn chunk ->
      if same?.(hd(chunk)) do
        for {:eq, _s, a} <- chunk, do: {:eq, :answer, a}
      else
        for(step <- chunk, s <- said_index(step), do: {:del, :said, s}) ++
          for step <- chunk, a <- answer_index(step), do: {:ins, :answer, a}
      end
    end)
    |> Enum.uniq_by(fn {_kind, side, index} -> {side, index} end)
    |> Enum.map(fn
      {kind, :said, index} -> {kind, elem(said_words, index)}
      {kind, :answer, index} -> {kind, elem(answer_words, index)}
    end)
  end

  defp said_index({:eq, s, _a}), do: [s]
  defp said_index({:del, s}), do: [s]
  defp said_index({:ins, _a}), do: []

  defp answer_index({:eq, _s, a}), do: [a]
  defp answer_index({:ins, a}), do: [a]
  defp answer_index({:del, _s}), do: []

  # Uma parte igual liga as duas palavras: se uma muda, a outra muda junto, até nada mais mudar. Devolve as
  # palavras da fala que mudam.
  defp spread(pairs, said_out, answer_out) do
    {next_said, next_answer} =
      Enum.reduce(pairs, {said_out, answer_out}, fn {s, a}, {said, answer} ->
        if MapSet.member?(said, s) or MapSet.member?(answer, a),
          do: {MapSet.put(said, s), MapSet.put(answer, a)},
          else: {said, answer}
      end)

    if {next_said, next_answer} == {said_out, answer_out},
      do: said_out,
      else: spread(pairs, next_said, next_answer)
  end

  defp split_marked(text, marked) do
    case marked |> Enum.map(&String.split/1) |> Enum.reject(&(&1 == [])) |> Enum.uniq() do
      [] ->
        [{text, false}]

      spans ->
        regex =
          spans
          |> Enum.sort_by(&(&1 |> Enum.join(" ") |> String.length()), :desc)
          |> Enum.map_join("|", &span_pattern/1)
          |> Regex.compile!("iu")

        cut(text, regex |> Regex.scan(text, return: :index) |> Enum.map(&hd/1), 0)
    end
  end

  # O trecho como padrão: as palavras dele, com o apóstrofo que vale o reto, e o que a fala pode ter entre elas.
  # Ele começa e termina em limite de palavra, como as regras fixas do Judge.
  defp span_pattern(words) do
    body =
      Enum.map_join(words, @gap, fn word ->
        word
        |> String.replace(["’", "‘"], "'")
        |> Regex.escape()
        |> String.replace("'", @apostrophes)
      end)

    "(?<![\\p{L}\\p{N}])(?:#{body})(?![\\p{L}\\p{N}])"
  end

  # Os pedaços de `text`, com os trechos achados (em bytes) marcados.
  defp cut(text, [], position), do: rest(text, position)

  defp cut(text, [{start, length} | found], position) do
    before = binary_part(text, position, start - position)

    [{before, false}, {binary_part(text, start, length), true}]
    |> Enum.reject(fn {piece, _marked?} -> piece == "" end)
    |> Kernel.++(cut(text, found, start + length))
  end

  defp rest(text, position) do
    case binary_part(text, position, byte_size(text) - position) do
      "" -> []
      piece -> [{piece, false}]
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
