defmodule FluencyLab.Judge.Status do
  @moduledoc """
  O estado do serviço, na saúde e na recarga. `problems` diz por que ele está sem pacote ou por que
  recusou o novo, e fica vazio com `status: :ok`.
  """

  alias FluencyLab.Judge.Verdict

  @enforce_keys [:status, :pack_version, :judge_code_sha256, :problems]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          status: :ok | :unavailable | :rejected,
          pack_version: String.t() | nil,
          judge_code_sha256: String.t(),
          problems: [String.t()]
        }

  @statuses %{"ok" => :ok, "unavailable" => :unavailable, "rejected" => :rejected}

  @doc false
  def from_json(
        %{"status" => status, "pack_version" => version, "judge_code_sha256" => code} = body
      ) do
    with {:ok, status} <- Map.fetch(@statuses, status),
         true <- is_nil(version) or Verdict.pack_version?(version),
         true <- code_sha256?(code),
         {:ok, problems} <- problems(status, body) do
      {:ok,
       %__MODULE__{
         status: status,
         pack_version: version,
         judge_code_sha256: code,
         problems: problems
       }}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  defp code_sha256?(code) when is_binary(code), do: Regex.match?(~r/^[0-9a-f]{64}$/, code)
  defp code_sha256?(_), do: false

  defp problems(:ok, body), do: if(Map.has_key?(body, "problems"), do: :error, else: {:ok, []})

  defp problems(_status, %{"problems" => [_ | _] = problems}) do
    if Enum.all?(problems, &is_binary/1), do: {:ok, problems}, else: :error
  end

  defp problems(_status, _body), do: :error
end
