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
  end

  test "same_words?/2 ignora maiúsculas, pontuação e o apóstrofo curvo" do
    assert DrillText.same_words?("I’m OK!", "i'm ok")
    refute DrillText.same_words?("I'm OK", "I am OK")
  end
end
