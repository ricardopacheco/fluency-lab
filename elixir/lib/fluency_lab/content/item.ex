defmodule FluencyLab.Content.Item do
  @moduledoc """
  A identidade de um exercício: o ID e o tipo não mudam (regras 3 e 5 da carga, docs/03).

  O que muda fica em `FluencyLab.Content.ItemVersion`. `retired_load_id` diz em que carga o item saiu
  do pacote; o item aposentado some dos drills e continua aqui, para o histórico (regra 4).
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias FluencyLab.Content.{ItemVersion, Load, Row}

  @types [:cue_pt, :transform, :frame, :chunk]

  @primary_key {:id, :string, autogenerate: false}
  schema "content_items" do
    field :type, Ecto.Enum, values: @types
    belongs_to :current_version, ItemVersion
    belongs_to :retired_load, Load
    has_many :versions, ItemVersion
  end

  @type t :: %__MODULE__{}

  def retired?(%__MODULE__{retired_load_id: load_id}), do: not is_nil(load_id)

  @doc false
  def from_pack(row) do
    identity =
      %__MODULE__{}
      |> Row.cast_exact(row, [:id, :type])
      |> Row.require_fields([:id, :type])

    case {apply_action(identity, :validate), get_change(identity, :type)} do
      {{:ok, item}, type} ->
        with {:ok, version} <- ItemVersion.from_pack(row, type), do: {:ok, {item, version}}

      {{:error, changeset}, _} ->
        Row.finish(changeset, %{}, [])
    end
  end
end
