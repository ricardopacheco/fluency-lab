defmodule FluencyLab.Judge.HTTP do
  @moduledoc """
  O cliente HTTP do serviço de julgamento. O último argumento de cada função vai direto ao `Req`,
  e os testes o usam para trocar o `:plug` ou a `:base_url`.

  Sem retentativa, nem no `GET`: o padrão do `Req` repete um 503 por segundos, e o serviço em 503 é
  um estado do contrato. Quem chama decide o que dizer.
  """

  @behaviour FluencyLab.Judge

  alias FluencyLab.Judge.{Status, Verdict}

  # Os números estão explicados no elixir/README.md, "Judge".
  @connect_timeout 500
  @receive_timeout 500
  @reload_timeout 5_000

  @impl true
  def judge(item_id, answer, pack, options \\ [])

  def judge(item_id, answer, %{version: version, content_sha256: sha}, options)
      when is_binary(item_id) and is_binary(answer) and is_binary(version) and is_binary(sha) do
    # O Jason cita o texto no erro de um binário inválido: ele não pode nem chegar lá.
    if String.valid?(item_id) and String.valid?(answer) do
      json = %{item_id: item_id, answer: answer}
      request_options = [method: :post, url: "/v1/judge", json: json]

      with {:ok, response} <- request(request_options, @receive_timeout, options) do
        judged(response, %{version: version, content_sha256: sha})
      end
    else
      {:error, :invalid_request}
    end
  end

  # Uma cláusula para o resto, e não um FunctionClauseError, porque o relatório dele traz os argumentos.
  def judge(_item_id, _answer, _pack, _options), do: {:error, :invalid_request}

  @impl true
  def health(options \\ []) do
    with {:ok, response} <- request([method: :get, url: "/v1/health"], @receive_timeout, options) do
      case {response.status, Status.from_json(response.body)} do
        {200, {:ok, %Status{status: :ok, pack_version: version} = status}}
        when is_binary(version) ->
          {:ok, status}

        {503, {:ok, %Status{status: :unavailable, pack_version: nil} = status}} ->
          {:error, {:no_pack, status}}

        _ ->
          {:error, :out_of_contract}
      end
    end
  end

  @impl true
  def reload(options \\ []) do
    with {:ok, response} <- request([method: :post, url: "/v1/reload"], @reload_timeout, options) do
      case {response.status, Status.from_json(response.body)} do
        {200, {:ok, %Status{status: :ok, pack_version: version} = status}}
        when is_binary(version) ->
          {:ok, status}

        # Traz o que continua carregado, ou null se nada estava.
        {409, {:ok, %Status{status: :rejected} = status}} ->
          {:error, {:rejected, status}}

        _ ->
          {:error, :out_of_contract}
      end
    end
  end

  defp request(request_options, receive_timeout, options) do
    [
      base_url: Application.fetch_env!(:fluency_lab, __MODULE__)[:base_url],
      retry: false,
      redirect: false,
      connect_options: [timeout: @connect_timeout],
      receive_timeout: receive_timeout
    ]
    |> Req.new()
    |> Req.merge(request_options)
    |> Req.merge(options)
    |> Req.request()
    |> case do
      {:ok, %Req.Response{} = response} -> {:ok, response}
      {:error, %Req.TransportError{reason: reason}} -> {:error, {:unavailable, reason}}
      {:error, _exception} -> {:error, :out_of_contract}
    end
  end

  # O pacote vem antes do status: um 404 de outro pacote fala do pacote, não do item (regra 8 da carga).
  # A versão e o content_sha256 vêm juntos em toda resposta, e os dois são null juntos, sem pacote.
  defp judged(
         %Req.Response{
           status: status,
           body: %{"pack_version" => version, "content_sha256" => sha} = body
         },
         expected
       ) do
    got = %{version: version, content_sha256: sha}

    cond do
      is_nil(version) and is_nil(sha) -> judged_body(status, body)
      not (Verdict.pack_version?(version) and Verdict.sha256?(sha)) -> {:error, :out_of_contract}
      got != expected -> {:error, {:pack_mismatch, %{expected: expected, got: got}}}
      true -> judged_body(status, body)
    end
  end

  defp judged(%Req.Response{}, _expected), do: {:error, :out_of_contract}

  defp judged_body(200, body) do
    case Verdict.from_json(body) do
      {:ok, verdict} -> {:ok, verdict}
      :error -> {:error, :out_of_contract}
    end
  end

  defp judged_body(404, %{"error" => "unknown_item", "pack_version" => version})
       when is_binary(version),
       do: {:error, :unknown_item}

  defp judged_body(413, %{"error" => "body_too_large"}), do: {:error, :answer_too_long}

  defp judged_body(422, %{"error" => "invalid_request", "detail" => [_ | _] = detail}) do
    cond do
      not Enum.all?(detail, &detail_entry?/1) -> {:error, :out_of_contract}
      Enum.any?(detail, &answer_too_long?/1) -> {:error, :answer_too_long}
      Enum.any?(detail, &answer_not_speech?/1) -> {:error, :answer_not_speech}
      true -> {:error, :invalid_request}
    end
  end

  defp judged_body(503, %{"error" => "no_pack", "pack_version" => nil, "problems" => [_ | _]}),
    do: {:error, :no_pack}

  defp judged_body(_status, _body), do: {:error, :out_of_contract}

  defp detail_entry?(%{"loc" => [_ | _], "type" => type, "msg" => msg})
       when is_binary(type) and is_binary(msg),
       do: true

  defp detail_entry?(_), do: false

  defp answer_too_long?(%{"loc" => ["body", "answer"], "type" => "string_too_long"}), do: true
  defp answer_too_long?(_), do: false

  # A palavra acima do limite (`word_max_chars`). O `msg` é texto livre e não serve para separar os casos.
  defp answer_not_speech?(%{"loc" => ["body", "answer"], "type" => "value_error"}), do: true
  defp answer_not_speech?(_), do: false
end
