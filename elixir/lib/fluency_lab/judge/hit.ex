defmodule FluencyLab.Judge.Hit do
  @moduledoc """
  Um achado de uma regra fixa.

  Para marcar o achado na tela, use `span`: `start` e `end` contam na resposta sem hesitações e com
  os espaços colapsados, e não no que o usuário disse. `span` é a fala do usuário, por isso fica
  fora do `inspect`.
  """

  @derive {Inspect, except: [:span]}
  @enforce_keys [:linter, :rule_id, :type, :span, :start, :end]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          linter: String.t(),
          rule_id: String.t(),
          type: String.t(),
          span: String.t(),
          start: non_neg_integer(),
          end: non_neg_integer()
        }

  @doc false
  def from_json(%{
        "linter" => linter,
        "rule_id" => rule_id,
        "type" => type,
        "span" => span,
        "start" => start,
        "end" => stop
      })
      when is_binary(linter) and is_binary(rule_id) and is_binary(type) and is_binary(span) and
             is_integer(start) and is_integer(stop) and start >= 0 and start <= stop do
    {:ok,
     %__MODULE__{
       linter: linter,
       rule_id: rule_id,
       type: type,
       span: span,
       start: start,
       end: stop
     }}
  end

  def from_json(_), do: :error
end
