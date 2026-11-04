defmodule FluencyLab.Judge.Verdict do
  @moduledoc """
  O julgamento de uma resposta. `review` traz os motivos para a tentativa ir à revisão diária
  (`data/README.md`, "Os motivos de `review`"), e fica vazio se ela não vai.

  `pack_version` e `content_sha256` dizem de que pacote saiu o veredito (regra 8 da carga, docs/03).

  ## As marcas da resposta que não dá para conferir

  A fala longa demais para o `Judge` e a "palavra" que não é fala viram não reconhecida, com a marca
  `:too_long` ou `:not_speech` entre os motivos de `review` (docs/03, "Gravação"; docs/07, item 62). As
  duas são do app, e não do serviço: `unchecked/2` monta o veredito, e o serviço que mandar uma delas
  responde fora do contrato. Este módulo é o único lugar que as define.
  """

  alias FluencyLab.Judge.Hit

  @enforce_keys [:result, :hits, :review, :pack_version, :content_sha256]
  defstruct @enforce_keys

  @type result :: :certo | :errado | :nao_reconhecido
  @type unchecked_reason :: :too_long | :not_speech
  @type review_reason ::
          :conflito | :lacuna_aberta | :reticencias | :nao_reconhecido | unchecked_reason()

  @type t :: %__MODULE__{
          result: result(),
          hits: [Hit.t()],
          review: [review_reason()],
          pack_version: String.t(),
          content_sha256: String.t()
        }

  # Átomos conhecidos em compilação: um valor novo vindo da rede vira erro, nunca um átomo novo.
  @results %{"certo" => :certo, "errado" => :errado, "nao_reconhecido" => :nao_reconhecido}
  @reviews %{
    "conflito" => :conflito,
    "lacuna_aberta" => :lacuna_aberta,
    "reticencias" => :reticencias,
    "nao_reconhecido" => :nao_reconhecido
  }

  # O erro do `Judge` e a marca que ele vira.
  @unchecked %{answer_too_long: :too_long, answer_not_speech: :not_speech}

  @doc """
  Todos os motivos de `review` que uma tentativa pode gravar: os do serviço e as marcas do app. É a lista
  do `Ecto.Enum` da coluna e da conferência do `Attempts`.
  """
  @spec review_reasons() :: [review_reason()]
  def review_reasons, do: Map.values(@reviews) ++ unchecked_reasons()

  @doc "As marcas da resposta que não dá para conferir: `:too_long` e `:not_speech`."
  @spec unchecked_reasons() :: [unchecked_reason()]
  def unchecked_reasons, do: Map.values(@unchecked)

  @doc """
  O veredito de uma resposta que o `Judge` recusou conferir por causa dela: `:answer_too_long` vira a marca
  `:too_long`, e `:answer_not_speech`, a `:not_speech`. É não reconhecida, sem achados, com o pacote da
  sessão. Outro erro devolve `:error`, e continua erro.
  """
  @spec unchecked(FluencyLab.Judge.judge_error(), FluencyLab.Judge.pack()) :: {:ok, t()} | :error
  def unchecked(judge_error, %{version: version, content_sha256: sha}) do
    with {:ok, mark} <- Map.fetch(@unchecked, judge_error) do
      {:ok,
       %__MODULE__{
         result: :nao_reconhecido,
         hits: [],
         review: [:nao_reconhecido, mark],
         pack_version: version,
         content_sha256: sha
       }}
    end
  end

  @doc "O pacote de que saiu o veredito, na forma de `FluencyLab.Judge.pack()`."
  @spec pack(t()) :: FluencyLab.Judge.pack()
  def pack(%__MODULE__{pack_version: version, content_sha256: sha}),
    do: %{version: version, content_sha256: sha}

  @doc false
  def from_json(%{
        "pack_version" => version,
        "content_sha256" => sha,
        "result" => result,
        "hits" => hits,
        "review" => review
      }) do
    with true <- pack_version?(version),
         true <- sha256?(sha),
         {:ok, result} <- Map.fetch(@results, result),
         {:ok, hits} <- map_all(hits, &Hit.from_json/1),
         {:ok, review} <- map_all(review, &Map.fetch(@reviews, &1)) do
      {:ok,
       %__MODULE__{
         result: result,
         hits: hits,
         review: review,
         pack_version: version,
         content_sha256: sha
       }}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  @doc false
  def pack_version?(version) when is_binary(version),
    do: Regex.match?(~r/^\d{4}\.\d{2}\.\d{2}-\d+$/, version)

  def pack_version?(_), do: false

  @doc false
  # O formato de `content_sha256` e de `judge_code_sha256` (`volatile` no contrato).
  def sha256?(value) when is_binary(value), do: Regex.match?(~r/^[0-9a-f]{64}$/, value)
  def sha256?(_), do: false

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
