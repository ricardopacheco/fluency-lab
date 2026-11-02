defmodule FluencyLab.Attempts.Outcome do
  @moduledoc """
  O que uma tentativa vale: o resultado final, se conta, por que não conta e os pontos. É uma função
  pura, a única a decidir isso (docs/03, "Fluxo de correção", "Ouvinte exigente" e "Pontuação").

  | Situação | `result` | `not_counted_reason` |
  |---|---|---|
  | Certa ou errada | `:certo`, `:errado` | nenhum: conta |
  | Não reconhecida | `:nao_reconhecido` | `:not_recognized` |
  | As transcrições divergem | `:divergente` | `:repeat_request`: o app pede para repetir |
  | Divergem de novo, sem mais pedidos | `:nao_entendido` | `:not_understood` |
  | Não reconhecida ou divergente depois de um erro | `:nao_reconhecido`, `:divergente` | `:internal_mark` |
  | Repetição em voz alta, de treino | qualquer um | `:training_repeat` |
  | Repetição do fim do dia, julgada à parte | qualquer um | `:end_of_day` |

  `kind` decide primeiro: a repetição de treino e a do fim do dia nunca contam, seja qual for o resultado.
  """

  alias FluencyLab.Settings.Values

  @type input :: %{
          display_result: atom(),
          proof_result: atom(),
          kind: :drill | :training_repeat | :end_of_day,
          after_error: boolean(),
          not_understood: boolean(),
          self_corrected: boolean()
        }

  @doc """
  Devolve `{:ok, %{result, counted, not_counted_reason, points}}`. Os pontos vêm de `values`, a versão
  do `Settings` gravada com a tentativa. `not_understood: true` só vale numa tentativa normal cujas
  transcrições divergem e fora da nova tentativa depois de um erro: ali não há pedidos de repetição.
  """
  @spec evaluate(input(), Values.t()) :: {:ok, map()} | {:error, {:invalid, [:not_understood]}}
  def evaluate(%{not_understood: true} = input, _values)
      when input.display_result == input.proof_result or input.kind != :drill or input.after_error do
    {:error, {:invalid, [:not_understood]}}
  end

  def evaluate(input, %Values{} = values) do
    result = result(input)
    reason = not_counted_reason(input.kind, result, input.after_error)

    {:ok,
     %{
       result: result,
       counted: is_nil(reason),
       not_counted_reason: reason,
       points: if(is_nil(reason), do: points(result, input.self_corrected, values))
     }}
  end

  defp result(%{display_result: same, proof_result: same}), do: same
  defp result(%{not_understood: true}), do: :nao_entendido
  defp result(_diverged), do: :divergente

  defp not_counted_reason(:training_repeat, _result, _after_error), do: :training_repeat
  defp not_counted_reason(:end_of_day, _result, _after_error), do: :end_of_day
  defp not_counted_reason(:drill, result, _after_error) when result in [:certo, :errado], do: nil
  defp not_counted_reason(:drill, :nao_entendido, _after_error), do: :not_understood
  defp not_counted_reason(:drill, _unjudged, true), do: :internal_mark
  defp not_counted_reason(:drill, :nao_reconhecido, false), do: :not_recognized
  defp not_counted_reason(:drill, :divergente, false), do: :repeat_request

  defp points(:certo, true, values), do: values.points_self_corrected
  defp points(:certo, false, values), do: values.points_correct
  defp points(:errado, _self_corrected, values), do: values.points_wrong
end
