defmodule FluencyLab.Content.ItemVersion do
  @moduledoc """
  A forma de um item num momento (regra 5 da carga, docs/03). Nunca muda depois de gravada: a
  tentativa aponta a versão que praticou, e a repetição espaçada continua no item.

  Os campos estruturados ficam em JSON, na ordem do pacote. A ordem importa: a resposta destacada
  é a primeira forma neutra de `accepted`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias FluencyLab.Content.{Item, Load, Row}

  @prompt_keys %{
    cue_pt: ["pt"],
    transform: ["from", "cue"],
    frame: ["question"],
    chunk: ["situation_pt"]
  }

  # Os campos que só existem em alguns tipos (data/README.md, "Campos de cada tipo").
  @lists_by_type %{
    cue_pt: [:accepted],
    transform: [:accepted],
    chunk: [:accepted],
    frame: [:frames, :structure, :examples]
  }
  @common_required [:theme, :cefr, :ai_generated, :prompt, :rule_ids, :registers, :notes, :source]
  @optional_by_type %{frame: [:model_answer, :linters_off]}
  @cefr ~w(A1 A2 B1 B2 C1 C2)

  @content_fields @common_required ++
                    [:accepted, :frames, :model_answer, :structure, :examples, :linters_off]

  schema "content_item_versions" do
    belongs_to :item, Item, type: :string
    belongs_to :content_load, Load
    field :number, :integer
    field :theme, :string
    field :cefr, :string
    field :ai_generated, :boolean
    field :prompt, :map
    field :accepted, {:array, :string}
    field :frames, {:array, :string}
    field :model_answer, :string
    field :structure, {:array, :string}
    field :examples, {:array, :string}
    field :linters_off, {:array, :string}
    field :rule_ids, {:array, :string}
    field :registers, :map
    field :notes, :map
    field :source, :map
  end

  @type t :: %__MODULE__{}

  @doc "A licença do item, que fica junto da fonte (docs/03: \"Cada item guarda sua fonte e sua licença\")."
  def license(%__MODULE__{source: source}), do: source["license"]

  @doc "O que torna duas versões a mesma."
  def content(%__MODULE__{} = version), do: Map.take(version, @content_fields)

  @doc false
  def from_pack(row, type) do
    lists = Map.fetch!(@lists_by_type, type)
    optional = Map.get(@optional_by_type, type, [])
    single = if type == :frame, do: [:model_answer], else: []
    allowed = @common_required ++ lists ++ optional
    known_keys = ~w(id type status) ++ Enum.map(allowed, &Atom.to_string/1)

    %__MODULE__{}
    |> Row.cast_exact(row, allowed)
    |> Row.require_fields(@common_required ++ lists ++ single)
    |> Row.require_lists(lists)
    |> validate_inclusion(:cefr, @cefr, message: "não é um nível CEFR")
    |> validate_change(:prompt, &prompt_errors(&1, &2, type))
    |> validate_change(:source, &source_errors/2)
    |> Row.finish(row, known_keys)
  end

  defp prompt_errors(:prompt, prompt, type) do
    for key <- Map.fetch!(@prompt_keys, type), not is_binary(prompt[key]) do
      {:prompt, "sem a chave #{key}"}
    end
  end

  defp source_errors(:source, source) do
    cond do
      not is_binary(source["license"]) or source["license"] == "" -> [source: "sem licença"]
      not is_binary(source["kind"]) -> [source: "sem o tipo da fonte"]
      true -> []
    end
  end
end
