defmodule FluencyLab.Content.Card do
  @moduledoc """
  Uma ficha de contração (`data/README.md`, "`content/contractions/contractions.json`"). O ID é a
  própria contração. Como nas regras, o texto é atualizado no lugar, e a ficha que sai do pacote
  fica aposentada, porque o feedback e a aprovação do áudio vão apontar para ela.

  O áudio não fica aqui: o conteúdo no banco é só texto. O campo `audio` do pacote é `null` em
  todas as fichas, com o formato ainda por definir (`data/README.md`), e um valor preenchido é recusado até
  esse formato existir.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias FluencyLab.Content.{Load, Row}

  @required [
    :contraction,
    :group,
    :register,
    :full,
    :ipa_us,
    :ipa_uk,
    :sounds_like,
    :warnings_en,
    :warnings_pt,
    :examples
  ]
  @optional [:written, :sounds_like_uk, :wrong, :rule_ids]
  @registers ~w(standard informal nonstandard)

  @primary_key {:contraction, :string, autogenerate: false}
  schema "content_cards" do
    field :group, :string
    field :register, :string
    field :written, :boolean, default: true
    field :full, {:array, :string}
    field :ipa_us, {:array, :string}
    field :ipa_uk, {:array, :string}
    field :sounds_like, :string
    field :sounds_like_uk, :string
    field :warnings_en, {:array, :string}
    field :warnings_pt, {:array, :string}
    field :examples, {:array, :string}
    field :wrong, {:array, :map}, default: []
    field :rule_ids, {:array, :string}, default: []
    belongs_to :retired_load, Load
  end

  @type t :: %__MODULE__{}

  def retired?(%__MODULE__{retired_load_id: load_id}), do: not is_nil(load_id)

  @doc false
  def content(%__MODULE__{} = card), do: Map.take(card, @required ++ @optional)

  @doc false
  def from_pack(%{"audio" => audio}) when not is_nil(audio),
    do: {:error, ["audio preenchido, e o formato dele ainda não existe"]}

  def from_pack(row) do
    %__MODULE__{}
    |> Row.cast_exact(row, @required ++ @optional)
    |> Row.require_fields(@required)
    |> Row.require_lists([:full, :ipa_us, :ipa_uk, :examples])
    |> validate_inclusion(:register, @registers, message: "não é um registro conhecido")
    |> Row.finish(row, ~w(status audio) ++ Enum.map(@required ++ @optional, &Atom.to_string/1))
  end
end
