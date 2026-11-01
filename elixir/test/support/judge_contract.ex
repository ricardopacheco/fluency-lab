defmodule FluencyLab.JudgeContract do
  @moduledoc """
  O contrato do Judge (`data/contracts/judge/v1.json`) nos termos do cliente: como cada exemplo se
  chama e o que deve voltar. Serve aos testes com `plug`, aos de `:integration` e aos mocks.

  As funções não têm cláusula genérica de propósito: um caso novo no contrato as faz falhar.
  """

  alias FluencyLab.Judge.{HTTP, Hit, Status, Verdict}

  @path Path.expand("../../../data/contracts/judge/v1.json", __DIR__)

  @results %{"certo" => :certo, "errado" => :errado, "nao_reconhecido" => :nao_reconhecido}
  @reviews %{
    "conflito" => :conflito,
    "lacuna_aberta" => :lacuna_aberta,
    "reticencias" => :reticencias,
    "nao_reconhecido" => :nao_reconhecido
  }

  # A versão das amostras do contrato.
  def sample_version, do: "2026.10.31-1"

  def load, do: @path |> File.read!() |> Jason.decode!()
  def examples, do: load()["examples"]
  def results, do: @results
  def reviews, do: @reviews

  @doc "Os pedidos que a API do cliente consegue montar. Os outros (campo a mais etc.) ele nunca envia."
  def client_can_send?(%{"request" => request}),
    do: request |> Map.keys() |> Enum.sort() == ["answer", "item_id"]

  def client_can_send?(%{"path" => "/v1/judge"}), do: false
  def client_can_send?(_health_or_reload), do: true

  def call(%{"path" => "/v1/judge"} = example, version, options) do
    {item_id, answer} = judge_args(example)
    HTTP.judge(item_id, answer, version, options)
  end

  def call(%{"path" => "/v1/health"}, _version, options), do: HTTP.health(options)
  def call(%{"path" => "/v1/reload"}, _version, options), do: HTTP.reload(options)

  defp judge_args(%{"request" => %{"item_id" => item_id, "answer" => answer}}),
    do: {item_id, answer}

  defp judge_args(_example), do: {"W01-001", "I need to sleep."}

  @doc "O que o cliente deve devolver, sem os campos voláteis. Compare com `mask/1`."
  def expected(%{"path" => "/v1/judge", "status" => 200, "response" => response}, version) do
    {:ok,
     %Verdict{
       result: Map.fetch!(@results, response["result"]),
       hits: Enum.map(response["hits"], &hit/1),
       review: Enum.map(response["review"], &Map.fetch!(@reviews, &1)),
       pack_version: version
     }}
  end

  def expected(
        %{"path" => "/v1/judge", "status" => 404, "response" => %{"error" => "unknown_item"}},
        _
      ),
      do: {:error, :unknown_item}

  def expected(
        %{"path" => "/v1/judge", "status" => 413, "response" => %{"error" => "body_too_large"}},
        _
      ),
      do: {:error, :answer_too_long}

  def expected(
        %{
          "path" => "/v1/judge",
          "status" => 422,
          "response" => %{"error" => "invalid_request"} = response
        },
        _
      ) do
    case response["detail"] do
      [%{"loc" => ["body", "answer"], "type" => "string_too_long"}] ->
        {:error, :answer_too_long}

      [%{"type" => type}] when type in ~w(extra_forbidden missing value_error) ->
        {:error, :invalid_request}
    end
  end

  def expected(
        %{"path" => "/v1/judge", "status" => 503, "response" => %{"error" => "no_pack"}},
        _
      ),
      do: {:error, :no_pack}

  def expected(
        %{"path" => "/v1/health", "status" => 200, "response" => %{"status" => "ok"}},
        version
      ),
      do: {:ok, status(:ok, version)}

  def expected(
        %{"path" => "/v1/health", "status" => 503, "response" => %{"status" => "unavailable"}},
        _
      ),
      do: {:error, {:no_pack, status(:unavailable, nil)}}

  def expected(
        %{"path" => "/v1/reload", "status" => 200, "response" => %{"status" => "ok"}},
        version
      ),
      do: {:ok, status(:ok, version)}

  def expected(
        %{"path" => "/v1/reload", "status" => 409, "response" => %{"status" => "rejected"}},
        version
      ),
      do: {:error, {:rejected, status(:rejected, version)}}

  @doc "Tira de um retorno do cliente o que muda com o pacote e o código (`volatile` no contrato)."
  def mask({:ok, %Status{} = status}), do: {:ok, mask_status(status)}
  def mask({:error, {tag, %Status{} = status}}), do: {:error, {tag, mask_status(status)}}
  def mask(other), do: other

  defp mask_status(%Status{problems: []} = status), do: %{status | judge_code_sha256: :volatile}

  defp mask_status(%Status{} = status),
    do: %{status | judge_code_sha256: :volatile, problems: :volatile}

  defp status(status, version) do
    %Status{
      status: status,
      pack_version: version,
      judge_code_sha256: :volatile,
      problems: if(status == :ok, do: [], else: :volatile)
    }
  end

  defp hit(hit) do
    %Hit{
      linter: hit["linter"],
      rule_id: hit["rule_id"],
      type: hit["type"],
      span: hit["span"],
      start: hit["start"],
      end: hit["end"]
    }
  end
end
