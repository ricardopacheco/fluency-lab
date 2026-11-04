defmodule FluencyLab.Speech.Status do
  @moduledoc """
  A saúde do serviço de transcrição (`health` no contrato `data/contracts/speech/v1.json`).

    * `status`: `:ok`, `:loading`, com o motor ainda carregando, ou `:unavailable`, com o motor sem carregar;
    * `origin`, `config_sha256` e `models` (`%{display: %{model, time_step_ms}, proof: ...}`): os do motor
      carregado, e `nil` antes de ele carregar;
    * `speech_code_sha256`: o hash do código do serviço;
    * `limits`: `%{max_duration_ms, body_max_bytes}`, os limites desta subida;
    * `problems`: por que o motor não carregou, só em `:unavailable`, e vazio nos outros.

  No `Speech.Fake`, sem serviço, só `status`, `origin` e `models` têm valor. O pedido de saúde não leva fala,
  então nada daqui é a fala do usuário.
  """

  alias FluencyLab.Speech.Transcription

  @enforce_keys [
    :status,
    :origin,
    :config_sha256,
    :models,
    :speech_code_sha256,
    :limits,
    :problems
  ]
  defstruct @enforce_keys

  @type model :: %{model: String.t(), time_step_ms: pos_integer() | nil}

  @type t :: %__MODULE__{
          status: :ok | :loading | :unavailable,
          origin: Transcription.origin() | nil,
          config_sha256: String.t() | nil,
          models: %{display: model(), proof: model()} | nil,
          speech_code_sha256: String.t() | nil,
          limits: %{max_duration_ms: pos_integer(), body_max_bytes: pos_integer()} | nil,
          problems: [String.t()]
        }

  @statuses %{"ok" => :ok, "loading" => :loading, "unavailable" => :unavailable}

  @doc false
  def from_json(
        %{
          "status" => status,
          "origin" => origin,
          "config_sha256" => config,
          "models" => models,
          "speech_code_sha256" => code,
          "limits" => limits
        } = body
      ) do
    with {:ok, status} <- Map.fetch(@statuses, status),
         true <- Transcription.sha256?(code),
         {:ok, limits} <- limits(limits),
         {:ok, engine} <- engine(status, origin, config, models),
         {:ok, problems} <- problems(status, body) do
      {:ok,
       struct!(
         __MODULE__,
         Map.merge(engine, %{
           status: status,
           speech_code_sha256: code,
           limits: limits,
           problems: problems
         })
       )}
    else
      _ -> :error
    end
  end

  def from_json(_), do: :error

  # O motor só tem origem, configuração e modelos depois de carregar, e então tem os três.
  defp engine(:ok, origin, config, models) do
    with {:ok, origin} <- Transcription.origin(origin),
         true <- Transcription.sha256?(config),
         {:ok, display} <- model(models, "display"),
         {:ok, proof} <- model(models, "proof") do
      {:ok, %{origin: origin, config_sha256: config, models: %{display: display, proof: proof}}}
    else
      _ -> :error
    end
  end

  defp engine(_not_loaded, nil, nil, nil),
    do: {:ok, %{origin: nil, config_sha256: nil, models: nil}}

  defp engine(_not_loaded, _origin, _config, _models), do: :error

  defp model(%{} = models, key) do
    case models[key] do
      %{"model" => model, "time_step_ms" => step}
      when is_binary(model) and model != "" and is_integer(step) and step > 0 ->
        {:ok, %{model: model, time_step_ms: step}}

      _ ->
        :error
    end
  end

  defp model(_models, _key), do: :error

  defp limits(%{"max_duration_ms" => duration, "body_max_bytes" => bytes})
       when is_integer(duration) and duration > 0 and is_integer(bytes) and bytes > 0,
       do: {:ok, %{max_duration_ms: duration, body_max_bytes: bytes}}

  defp limits(_), do: :error

  defp problems(:unavailable, %{"problems" => [_ | _] = problems}) do
    if Enum.all?(problems, &is_binary/1), do: {:ok, problems}, else: :error
  end

  defp problems(:unavailable, _body), do: :error

  defp problems(_status, body),
    do: if(Map.has_key?(body, "problems"), do: :error, else: {:ok, []})
end
