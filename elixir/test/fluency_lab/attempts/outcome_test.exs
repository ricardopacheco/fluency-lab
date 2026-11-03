defmodule FluencyLab.Attempts.OutcomeTest do
  use ExUnit.Case, async: true

  alias FluencyLab.Attempts.Outcome
  alias FluencyLab.Settings.Values

  @values %Values{points_correct: 100, points_self_corrected: 50, points_wrong: 0}

  defp evaluate(display, proof, opts \\ []) do
    input =
      Map.merge(
        %{
          display_result: display,
          proof_result: proof,
          kind: :drill,
          after_error: false,
          not_understood: false,
          self_corrected: false
        },
        Map.new(opts)
      )

    assert {:ok, outcome} = Outcome.evaluate(input, @values)
    outcome
  end

  defp counted(result, points),
    do: %{result: result, counted: true, not_counted_reason: nil, points: points}

  defp not_counted(result, reason),
    do: %{result: result, counted: false, not_counted_reason: reason, points: nil}

  test "as duas transcrições concordam: vale o resultado, e só certa e errada contam" do
    assert evaluate(:certo, :certo) == counted(:certo, 100)
    assert evaluate(:errado, :errado) == counted(:errado, 0)

    assert evaluate(:nao_reconhecido, :nao_reconhecido) ==
             not_counted(:nao_reconhecido, :not_recognized)
  end

  test "autocorreção: vale 50 só na certa" do
    assert evaluate(:certo, :certo, self_corrected: true) == counted(:certo, 50)
    assert evaluate(:errado, :errado, self_corrected: true) == counted(:errado, 0)

    assert evaluate(:nao_reconhecido, :nao_reconhecido, self_corrected: true) ==
             not_counted(:nao_reconhecido, :not_recognized)
  end

  test "os pontos vêm dos valores recebidos" do
    values = %Values{points_correct: 90, points_self_corrected: 40, points_wrong: 5}

    input = %{
      display_result: :certo,
      proof_result: :certo,
      kind: :drill,
      after_error: false,
      not_understood: false,
      self_corrected: false
    }

    assert {:ok, %{points: 90}} = Outcome.evaluate(input, values)
    assert {:ok, %{points: 40}} = Outcome.evaluate(%{input | self_corrected: true}, values)

    assert {:ok, %{points: 5}} =
             Outcome.evaluate(%{input | display_result: :errado, proof_result: :errado}, values)
  end

  test "as transcrições divergem: pede para repetir, e esgotado vira não entendido" do
    for {display, proof} <- [certo: :errado, errado: :nao_reconhecido, nao_reconhecido: :certo] do
      assert evaluate(display, proof) == not_counted(:divergente, :repeat_request)

      assert evaluate(display, proof, not_understood: true) ==
               not_counted(:nao_entendido, :not_understood)
    end
  end

  test "depois de um erro, o que não dá para julgar vira a marca interna" do
    assert evaluate(:nao_reconhecido, :nao_reconhecido, after_error: true) ==
             not_counted(:nao_reconhecido, :internal_mark)

    assert evaluate(:certo, :errado, after_error: true) ==
             not_counted(:divergente, :internal_mark)
  end

  test "depois de um erro, o que dá para julgar conta" do
    assert evaluate(:certo, :certo, after_error: true) == counted(:certo, 100)
    assert evaluate(:errado, :errado, after_error: true) == counted(:errado, 0)
  end

  test "a repetição de treino e a do fim do dia nunca contam, seja qual for o resultado" do
    for kind <- [:training_repeat, :end_of_day], after_error <- [true, false] do
      opts = [kind: kind, after_error: after_error]

      assert evaluate(:certo, :certo, opts) == not_counted(:certo, kind)
      assert evaluate(:errado, :errado, opts) == not_counted(:errado, kind)

      assert evaluate(:nao_reconhecido, :nao_reconhecido, opts) ==
               not_counted(:nao_reconhecido, kind)

      assert evaluate(:certo, :errado, opts) == not_counted(:divergente, kind)
    end
  end

  test "not_understood é recusado fora de uma divergência normal" do
    base = %{
      display_result: :certo,
      proof_result: :errado,
      kind: :drill,
      after_error: false,
      not_understood: true,
      self_corrected: false
    }

    invalid = {:error, {:invalid, [:not_understood]}}

    assert Outcome.evaluate(%{base | proof_result: :certo}, @values) == invalid
    assert Outcome.evaluate(%{base | after_error: true}, @values) == invalid
    assert Outcome.evaluate(%{base | kind: :end_of_day}, @values) == invalid
    assert Outcome.evaluate(%{base | kind: :training_repeat}, @values) == invalid
  end
end
