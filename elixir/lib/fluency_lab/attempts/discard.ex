defmodule FluencyLab.Attempts.Discard do
  @moduledoc """
  Uma gravação descartada antes do envio. Fica só isto: o áudio é apagado na hora, sem análise, e a
  contagem por item é mais um indício (docs/03, "Ouvinte exigente").
  """
  use Ecto.Schema

  alias FluencyLab.Content.Item

  schema "item_discards" do
    belongs_to :item, Item, type: :string
    field :practiced_on, :date
    field :discarded_at, :utc_datetime_usec
  end

  @type t :: %__MODULE__{}
end
