defmodule FluencyLab.Content.Rule do
  @moduledoc """
  Uma regra da biblioteca (`data/README.md`, "`content/rules/rules.jsonl`").

  Itens, fichas e regras fixas citam a regra pelo ID, então vale o mesmo dos itens: o ID não volta a
  ter outro sentido, e a regra que sai do pacote fica aposentada. O texto é atualizado no lugar, sem
  versão: nenhuma tentativa guarda o texto de uma regra, e o texto antigo está no commit da carga.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias FluencyLab.Content.{Load, Row}

  @required [
    :id,
    :category,
    :title,
    :cefr,
    :rule_en,
    :rule_pt,
    :reminder,
    :examples,
    :wrong,
    :sources
  ]
  @optional [:week, :notes]
  @categories ~w(grammar variety lexical pronunciation)

  @primary_key {:id, :string, autogenerate: false}
  schema "content_rules" do
    field :category, :string
    field :title, :string
    field :cefr, :string
    field :week, :integer
    field :rule_en, :string
    field :rule_pt, :string
    field :reminder, :string
    field :examples, {:array, :string}
    field :wrong, {:array, :map}
    field :sources, {:array, :string}
    field :notes, :string
    belongs_to :retired_load, Load
  end

  @type t :: %__MODULE__{}

  def retired?(%__MODULE__{retired_load_id: load_id}), do: not is_nil(load_id)

  @doc false
  def content(%__MODULE__{} = rule), do: Map.take(rule, @required ++ @optional)

  @doc false
  def from_pack(row) do
    %__MODULE__{}
    |> Row.cast_exact(row, @required ++ @optional)
    |> Row.require_fields(@required)
    |> Row.require_lists([:examples, :sources])
    |> validate_inclusion(:category, @categories, message: "não é uma categoria conhecida")
    |> Row.finish(row, ~w(status) ++ Enum.map(@required ++ @optional, &Atom.to_string/1))
  end
end
