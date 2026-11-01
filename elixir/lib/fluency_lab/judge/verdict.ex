defmodule FluencyLab.Judge.Verdict do
  @moduledoc """
  O julgamento de uma resposta. `review` traz os motivos para a tentativa ir à revisão diária
  (`data/README.md`, "Os motivos de `review`"), e fica vazio se ela não vai.
  """

  alias FluencyLab.Judge.Hit

  @enforce_keys [:result, :hits, :review, :pack_version]
  defstruct @enforce_keys

  @type result :: :certo | :errado | :nao_reconhecido
  @type review_reason :: :conflito | :lacuna_aberta | :reticencias | :nao_reconhecido

  @type t :: %__MODULE__{
          result: result(),
          hits: [Hit.t()],
          review: [review_reason()],
          pack_version: String.t()
        }

  # Átomos conhecidos em compilação: um valor novo vindo da rede vira erro, nunca um átomo novo.
  @results %{"certo" => :certo, "errado" => :errado, "nao_reconhecido" => :nao_reconhecido}
  @reviews %{
    "conflito" => :conflito,
    "lacuna_aberta" => :lacuna_aberta,
    "reticencias" => :reticencias,
    "nao_reconhecido" => :nao_reconhecido
  }

  @doc false
  def from_json(%{
        "pack_version" => version,
        "result" => result,
        "hits" => hits,
        "review" => review
      }) do
    with true <- pack_version?(version),
         {:ok, result} <- Map.fetch(@results, result),
         {:ok, hits} <- map_all(hits, &Hit.from_json/1),
         {:ok, review} <- map_all(review, &Map.fetch(@reviews, &1)) do
      {:ok, %__MODULE__{result: result, hits: hits, review: review, pack_version: version}}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  @doc false
  def pack_version?(version) when is_binary(version),
    do: Regex.match?(~r/^\d{4}\.\d{2}\.\d{2}-\d+$/, version)

  def pack_version?(_), do: false

  defp map_all(values, fun) when is_list(values) do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, acc} ->
      case fun.(value) do
        {:ok, mapped} -> {:cont, {:ok, [mapped | acc]}}
        :error -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, mapped} -> {:ok, Enum.reverse(mapped)}
      :error -> :error
    end
  end

  defp map_all(_, _), do: :error
end
