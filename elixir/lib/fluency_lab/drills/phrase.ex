defmodule FluencyLab.Drills.Phrase do
  @moduledoc """
  A regra de "é a mesma frase", a única do app: a tela a usa para não repetir a forma que o usuário
  disse, para comparar a fala com a resposta e para o riscado do passo 3.

  Duas frases são a mesma quando têm as mesmas palavras, nesta forma:

    * a caixa não importa;
    * o apóstrofo curvo (`’` e `‘`) vale o reto, e o apóstrofo fica na palavra (`I'm` não é `Im`);
    * o hífen e os outros traços valem espaço (`well-known` é `well known`);
    * a outra pontuação não conta (`U.S.` é `US`, `home.` é `home`).
  """

  @doc """
  As palavras de `text`, na forma da regra. Um texto só de pontuação não tem palavra.

      iex> FluencyLab.Drills.Phrase.words("Well-known, I’M sure.")
      ["well", "known", "i'm", "sure"]
  """
  @spec words(String.t()) :: [String.t()]
  def words(text) when is_binary(text) do
    text
    |> String.downcase()
    |> String.replace(["’", "‘"], "'")
    |> String.replace(~r/\p{Pd}/u, " ")
    |> String.replace(~r/[^\p{L}\p{N}'\s]/u, "")
    |> String.split()
  end

  @doc "Se `one` e `other` são a mesma frase, pela regra do módulo."
  @spec same?(String.t(), String.t()) :: boolean()
  def same?(one, other), do: words(one) == words(other)
end
