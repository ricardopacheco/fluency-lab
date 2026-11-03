defmodule FluencyLab.Content.Load do
  @moduledoc """
  Uma carga real de um pacote (regra 6 da carga, docs/03). Nunca muda depois de gravada.

  A última carga é a versão em uso. `changes` diz o que aquela carga mudou, por ID:
  `%{"items" => %{"added" => [], "changed" => [], "retired" => [], "reactivated" => []}, "rules" => ..., "cards" => ...}`.
  """
  use Ecto.Schema

  schema "content_loads" do
    field :version, :string
    field :git_commit, :string
    field :pack_created_at, :utc_datetime
    field :content_sha256, :string
    field :judge_code_sha256, :string
    field :item_count, :integer
    field :rule_count, :integer
    field :card_count, :integer
    field :linter_count, :integer
    field :contractions_key_pt, {:array, :string}
    field :contractions_key_en, {:array, :string}
    field :changes, :map
    field :loaded_at, :utc_datetime
  end

  @type t :: %__MODULE__{}

  @doc "O pacote da carga, na forma que o `FluencyLab.Judge` confere: a versão e o `content_sha256`."
  @spec pack(t()) :: FluencyLab.Judge.pack()
  def pack(%__MODULE__{version: version, content_sha256: sha}),
    do: %{version: version, content_sha256: sha}

  @doc "A ordem das versões: data e depois a sequência, como número (`-10` vem depois de `-9`)."
  def version_order(version) do
    [date, sequence] = String.split(version, "-")
    {date, String.to_integer(sequence)}
  end
end
