defmodule FluencyLab.Settings.Values do
  @moduledoc """
  Os valores de uma versão do `Settings`, com a validação de tipo e de faixa.

  Um valor novo entra como campo aqui e numa migração que grava uma versão nova com ele. Numa
  versão antiga, o campo novo vem `nil`, porque ele ainda não existia.

  **De onde vêm as faixas** (proposta do agente de banco, estimativas): os pontos ficam em 0 a 100
  porque a média do dia é uma porcentagem (docs/03), e `points_wrong <= points_self_corrected <= points_correct`
  porque a nota não pode premiar o erro. `repeat_requests` vai de 0 (sem novo pedido) a 10, e
  `chunk_hint_words` de 1 (uma dica vazia não é dica) a 10.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @ranges [
    points_correct: 0..100,
    points_self_corrected: 0..100,
    points_wrong: 0..100,
    repeat_requests: 0..10,
    chunk_hint_words: 1..10
  ]
  @fields Keyword.keys(@ranges)

  @primary_key false
  embedded_schema do
    field :points_correct, :integer
    field :points_self_corrected, :integer
    field :points_wrong, :integer
    field :repeat_requests, :integer
    field :chunk_hint_words, :integer
  end

  @type t :: %__MODULE__{}

  @doc "Os nomes aceitos, em string, para recusar um valor que o app não conhece."
  def field_names, do: Enum.map(@fields, &Atom.to_string/1)

  @doc false
  def changeset(values, attrs) do
    values
    |> cast(attrs, @fields, message: fn _field, _meta -> "tem um valor inválido" end)
    |> validate_required(@fields, message: "está faltando")
    |> validate_ranges()
    |> validate_order()
  end

  defp validate_ranges(changeset) do
    Enum.reduce(@ranges, changeset, fn {field, first..last//_}, changeset ->
      validate_number(changeset, field,
        greater_than_or_equal_to: first,
        less_than_or_equal_to: last,
        message: "precisa estar entre #{first} e #{last}"
      )
    end)
  end

  defp validate_order(changeset) do
    wrong = get_field(changeset, :points_wrong)
    self_corrected = get_field(changeset, :points_self_corrected)
    correct = get_field(changeset, :points_correct)

    if is_integer(wrong) and is_integer(self_corrected) and is_integer(correct) and
         not (wrong <= self_corrected and self_corrected <= correct) do
      add_error(changeset, :points_self_corrected, "precisa ficar entre a errada e a certa")
    else
      changeset
    end
  end
end
