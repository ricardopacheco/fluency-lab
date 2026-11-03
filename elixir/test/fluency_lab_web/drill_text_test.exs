defmodule FluencyLabWeb.DrillTextTest do
  use ExUnit.Case, async: true

  alias FluencyLabWeb.DrillText

  defp plain(segments), do: Enum.map_join(segments, & &1.text)

  describe "segments/3" do
    test "o texto inteiro volta igual, em pedaços" do
      text = "She work at home, I'm sure."
      assert plain(DrillText.segments(text, ["She work"], ["I'm"])) == text
    end

    test "marca o trecho, sem depender de maiúsculas" do
      assert [
               %{text: "She work", marked: true, card: nil},
               %{text: " at home.", marked: false, card: nil}
             ] = DrillText.segments("She work at home.", ["she WORK"])
    end

    test "o trecho se acha com hesitação e pontuação entre as palavras, e marca o que foi dito" do
      assert [
               %{text: "He, um, work", marked: true},
               %{text: " from home.", marked: false}
             ] = DrillText.segments("He, um, work from home.", ["He work"])

      assert [%{text: "she uh... Work", marked: true}, _] =
               DrillText.segments("she uh... Work at home.", ["She work"])
    end

    test "o apóstrofo reto do trecho casa com o curvo da fala, mesmo com espaços a mais no trecho" do
      assert [%{text: "He don’t", marked: true}, %{text: " like it.", marked: false}] =
               DrillText.segments("He don’t like it.", ["He  don't"])
    end

    test "o que só parece hesitação não é: umbrella e mum continuam palavras" do
      assert [%{marked: false}] = DrillText.segments("He umbrella work.", ["He work"])
      assert [%{marked: false}] = DrillText.segments("He mum work.", ["He work"])
      assert [%{marked: false}] = DrillText.segments("He uh-huh work.", ["He work"])
    end

    test "o trecho começa e termina em limite de palavra" do
      assert [%{marked: false}] = DrillText.segments("The worker.", ["he work"])
    end

    test "cada ocorrência é marcada, e a contração dentro dela continua com link" do
      segments = DrillText.segments("I'm, um, sure. I’m sure.", ["I'm sure"], ["I'm"])

      assert Enum.filter(segments, & &1.marked) |> Enum.map_join("|", & &1.text) ==
               "I'm|, um, sure|I’m| sure"

      assert [%{text: "I'm", card: "I'm", marked: true} | _] = segments
    end

    test "um trecho que não está na frase não marca nada" do
      assert [%{text: "She works.", marked: false}] = DrillText.segments("She works.", ["um she"])
    end

    test "um trecho vazio não marca nada nem quebra" do
      assert [%{marked: false}] = DrillText.segments("She works.", ["", " "])
    end

    test "o texto do usuário é só texto para o regex" do
      text = "a.b (c) [d] * ?"
      assert plain(DrillText.segments(text, ["(c)", "*"], ["I'm"])) == text
      assert %{text: "(c)", marked: true} = Enum.at(DrillText.segments(text, ["(c)"]), 1)
    end

    test "a contração vira link, com o nome da ficha" do
      assert [%{text: "I'm", card: "I'm"}, %{text: " a dev.", card: nil}] =
               DrillText.segments("I'm a dev.", [], ["I'm"])
    end

    test "maiúsculas e o apóstrofo curvo levam à mesma ficha" do
      assert [_, %{text: "I’M", card: "I'm"}] = DrillText.segments("Yes, I’M", [], ["I'm"])
    end

    test "a parte de uma palavra não é contração" do
      assert [%{text: "Wanna", card: "wanna"}, %{text: " swanna", card: nil}] =
               DrillText.segments("Wanna swanna", [], ["wanna"])
    end

    test "a mais longa primeiro" do
      assert [%{card: "I'd've"}, _] = DrillText.segments("I'd've gone", [], ["I'd", "I'd've"])
    end

    test "uma contração dentro do trecho marcado fica marcada e com link" do
      assert [%{text: "Yes, ", marked: true}, %{text: "I'm", marked: true, card: "I'm"}] =
               DrillText.segments("Yes, I'm", ["Yes, I'm"], ["I'm"])
    end
  end

  describe "diff/2" do
    test "o riscado e a troca, como no esboço" do
      assert {:ok,
              [
                eq: "She",
                del: "work",
                ins: "works",
                eq: "at",
                eq: "home."
              ]} = DrillText.diff("She work at home.", "She works at home.")
    end

    test "maiúsculas e pontuação não viram mudança, e a palavra certa vem da resposta" do
      assert {:ok, [eq: "She", eq: "works", eq: "at", eq: "home."]} =
               DrillText.diff("she works at home", "She works at home.")
    end

    test "palavras a mais e a menos" do
      assert {:ok, changes} = DrillText.diff("She is working at home.", "She works at home.")

      assert {:del, "is"} in changes
      assert {:del, "working"} in changes
      assert {:ins, "works"} in changes
    end

    test "cada lado refaz a sua frase" do
      said = "She is working at home today."
      answer = "She works at home."
      assert {:ok, changes} = DrillText.diff(said, answer)

      assert for({kind, word} <- changes, kind != :del, do: word) |> Enum.join(" ") == answer
    end

    test "frases sem relação não viram uma correção inventada" do
      assert DrillText.diff("I have 38 years", "I'm a backend developer.") == :unrelated
      assert DrillText.diff("wrong", "She works at home.") == :unrelated
      assert DrillText.diff("", "She works.") == :unrelated
    end

    test "metade das palavras em comum é o limite" do
      assert {:ok, _} = DrillText.diff("She eats", "She works")
      assert DrillText.diff("We eats", "She works") == :unrelated
    end

    test "o hífen vale espaço: well known e well-known não são uma correção" do
      assert DrillText.diff("It's well known.", "It's well-known.") ==
               {:ok, [eq: "It's", eq: "well-known."]}

      assert DrillText.diff("It's well-known.", "It's well known.") ==
               {:ok, [eq: "It's", eq: "well", eq: "known."]}
    end

    test "uma palavra com hífen que muda em parte muda inteira, e a ordem é riscar e depois trocar" do
      assert DrillText.diff("It's well done.", "It's well-known.") ==
               {:ok, [eq: "It's", del: "well", del: "done.", ins: "well-known."]}
    end

    test "uma palavra a mais no meio de uma com hífen aparece uma vez só" do
      assert DrillText.diff("It's well big known.", "It's well-known.") ==
               {:ok, [eq: "It's", eq: "well-known.", del: "big"]}
    end
  end

  test "same_words?/2 segue a regra de Phrase: caixa, pontuação, apóstrofo curvo e hífen" do
    assert DrillText.same_words?("I’m OK!", "i'm ok")
    assert DrillText.same_words?("It's well known.", "it’s well-known")
    refute DrillText.same_words?("I'm OK", "I am OK")
  end
end
