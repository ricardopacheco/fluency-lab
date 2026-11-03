defmodule FluencyLab.Settings.Version do
  @moduledoc """
  Uma versão dos valores configuráveis. Nunca muda depois de gravada: cada tentativa aponta o `id` da
  versão que valia.
  """
  use Ecto.Schema

  alias FluencyLab.Settings.Values

  schema "settings_versions" do
    embeds_one :values, Values, on_replace: :raise
    timestamps(type: :utc_datetime, updated_at: false)
  end

  @type t :: %__MODULE__{}
end
