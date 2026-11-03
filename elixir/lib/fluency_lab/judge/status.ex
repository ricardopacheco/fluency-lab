defmodule FluencyLab.Judge.Status do
  @moduledoc """
  O estado do serviço, na saúde e na recarga. `problems` diz por que ele está sem pacote ou por que
  recusou o novo, e fica vazio com `status: :ok`.

  `pack_version` e `content_sha256` são os do pacote carregado, e os dois são `nil` juntos, sem pacote.
  """

  alias FluencyLab.Judge.Verdict

  @enforce_keys [:status, :pack_version, :content_sha256, :judge_code_sha256, :problems]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          status: :ok | :unavailable | :rejected,
          pack_version: String.t() | nil,
          content_sha256: String.t() | nil,
          judge_code_sha256: String.t(),
          problems: [String.t()]
        }

  @statuses %{"ok" => :ok, "unavailable" => :unavailable, "rejected" => :rejected}

  @doc "O pacote carregado no serviço, na forma de `FluencyLab.Judge.pack()`, ou `nil` sem pacote."
  @spec pack(t()) :: FluencyLab.Judge.pack() | nil
  def pack(%__MODULE__{pack_version: nil}), do: nil

  def pack(%__MODULE__{pack_version: version, content_sha256: sha}),
    do: %{version: version, content_sha256: sha}

  @doc false
  def from_json(
        %{
          "status" => status,
          "pack_version" => version,
          "content_sha256" => sha,
          "judge_code_sha256" => code
        } = body
      ) do
    with {:ok, status} <- Map.fetch(@statuses, status),
         true <- loaded_pack?(version, sha),
         true <- Verdict.sha256?(code),
         {:ok, problems} <- problems(status, body) do
      {:ok,
       %__MODULE__{
         status: status,
         pack_version: version,
         content_sha256: sha,
         judge_code_sha256: code,
         problems: problems
       }}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  # As duas metades da identidade do pacote vêm juntas, ou nenhuma.
  defp loaded_pack?(nil, nil), do: true
  defp loaded_pack?(version, sha), do: Verdict.pack_version?(version) and Verdict.sha256?(sha)

  defp problems(:ok, body), do: if(Map.has_key?(body, "problems"), do: :error, else: {:ok, []})

  defp problems(_status, %{"problems" => [_ | _] = problems}) do
    if Enum.all?(problems, &is_binary/1), do: {:ok, problems}, else: :error
  end

  defp problems(_status, _body), do: :error
end
