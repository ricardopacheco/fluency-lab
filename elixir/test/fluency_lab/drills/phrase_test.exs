defmodule FluencyLab.Drills.PhraseTest do
  use ExUnit.Case, async: true

  alias FluencyLab.Drills.Phrase

  doctest Phrase

  test "o hífen e os outros traços valem espaço" do
    assert Phrase.same?("well known", "well-known")
    assert Phrase.same?("It's well known.", "it’s WELL-KNOWN")
    assert Phrase.same?("nine to five", "nine–to—five")
  end

  test "a caixa e a pontuação não importam, e o apóstrofo curvo vale o reto" do
    assert Phrase.same?("I’m OK!", "i'm ok")
    assert Phrase.same?("U.S.", "US")
    assert Phrase.same?("Let me think...", "let me think")
  end

  test "o apóstrofo fica na palavra, e palavras diferentes continuam diferentes" do
    refute Phrase.same?("I'm OK", "Im OK")
    refute Phrase.same?("I'm OK", "I am OK")
    refute Phrase.same?("well known", "wellknown")
  end

  test "um texto só de pontuação não tem palavra" do
    assert Phrase.words(" — ... ") == []
  end
end
