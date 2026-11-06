defmodule FluencyLab.Storage.S3 do
  @moduledoc """
  O cliente do S3 local, o VersityGW, pelo próprio `Req`, com a assinatura `aws_sigv4` (docs/08, "A voz na
  tentativa"). Sem dependência nova e sem endereço padrão: sem `url`, `access_key_id` e
  `secret_access_key` na configuração, que só o `config/runtime.exs` preenche fora dos testes, nada sai, e o
  erro é `:not_configured`.

    * **Por caminho:** `<url>/<bucket>/<chave>`, como o VersityGW pede, no bucket de
      `FluencyLab.Storage.bucket/1`;
    * **Assinado por inteiro:** o corpo é um binário, então o `x-amz-content-sha256` é o sha256 dele, o
      mesmo que a tentativa grava em `audio_sha256`. O envio leva também o `Content-MD5`, que o S3 confere:
      um corpo que não confere é recusado, e nada fica;
    * **Sem retentativa nem redirecionamento,** como o `Judge` e o `Speech`;
    * **Os tempos:** 500 ms para conectar e 1.000 ms para a resposta. O envio roda na transação da tentativa,
      que segura a vaga de escrita do banco, e os outros escritores esperam até o `busy_timeout` de 2 s
      (estimativas do agente de banco, com a mediana medida de 7 ms para 1 MB; a medir no Dell).

  O último argumento de cada função vai direto ao `Req`; os testes o usam para trocar o `:plug`. Os erros
  são os de `FluencyLab.Storage` e nunca carregam o pedido, que tem a voz no corpo.
  """

  @behaviour FluencyLab.Storage

  alias FluencyLab.Storage

  @connect_timeout 500
  @receive_timeout 1_000

  # A região padrão do VersityGW. Ela só entra na assinatura.
  @region "us-east-1"

  @impl true
  def put(key, body, options \\ []) do
    md5 = :md5 |> :crypto.hash(body) |> Base.encode64()

    [method: :put, url: object(key), body: body, headers: [content_md5: md5]]
    |> request(options)
    |> done()
  end

  @impl true
  def delete(key, options \\ []) do
    [method: :delete, url: object(key)] |> request(options) |> done()
  end

  @impl true
  def list(prefix, continuation, options \\ []) do
    params =
      ["list-type": "2", prefix: prefix] ++
        if(continuation, do: ["continuation-token": continuation], else: [])

    case request([method: :get, url: "/" <> Storage.bucket(), params: params], options) do
      {:ok, %Req.Response{status: 200, body: body}} -> page(body)
      {:ok, %Req.Response{status: status}} -> {:error, {:status, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  @impl true
  def head_bucket(options \\ []) do
    [method: :head, url: "/" <> Storage.bucket()] |> request(options) |> done()
  end

  @impl true
  def create_bucket(options \\ []) do
    [method: :put, url: "/" <> Storage.bucket()] |> request(options) |> done()
  end

  defp request(request_options, options) do
    config = Application.get_env(:fluency_lab, __MODULE__, [])

    if Enum.all?([:url, :access_key_id, :secret_access_key], &(config[&1] not in [nil, ""])) do
      [
        base_url: config[:url],
        aws_sigv4: [
          access_key_id: config[:access_key_id],
          secret_access_key: config[:secret_access_key],
          service: :s3,
          region: @region
        ],
        retry: false,
        redirect: false,
        decode_body: false,
        connect_options: [timeout: @connect_timeout],
        receive_timeout: @receive_timeout
      ]
      |> Req.new()
      |> Req.merge(request_options)
      |> Req.merge(options)
      |> Req.request()
      |> case do
        {:ok, %Req.Response{} = response} -> {:ok, response}
        {:error, %Req.TransportError{reason: reason}} -> {:error, {:unavailable, reason}}
        # Uma exceção pode citar o pedido, e o pedido tem o corpo: ela fica aqui.
        {:error, _exception} -> {:error, :out_of_contract}
      end
    else
      {:error, :not_configured}
    end
  end

  # A chave vai no caminho, com o que não é letra, dígito, `-`, `_`, `.`, `~` ou `/` codificado.
  defp object(key) do
    "/" <> Storage.bucket() <> "/" <> URI.encode(key, &(&1 == ?/ or URI.char_unreserved?(&1)))
  end

  defp done({:ok, %Req.Response{status: status}}) when status in 200..299, do: :ok
  defp done({:ok, %Req.Response{status: status}}), do: {:error, {:status, status}}
  defp done({:error, reason}), do: {:error, reason}

  # A página da listagem (ListObjectsV2), pelo `:xmerl_sax_parser` do OTP, sem entidades nem DTD externo.
  defp page(xml) do
    state = %{in: nil, text: [], keys: [], truncated: nil, next: nil}

    options = [
      :disallow_entities,
      external_entities: :none,
      event_fun: &xml_event/3,
      event_state: state
    ]

    case :xmerl_sax_parser.stream(xml, options) do
      {:ok, %{truncated: "true", next: next} = page, _rest} when next not in [nil, ""] ->
        {:ok, %{keys: Enum.reverse(page.keys), next: next}}

      {:ok, %{truncated: truncated} = page, _rest} when truncated in [nil, "false"] ->
        {:ok, %{keys: Enum.reverse(page.keys), next: nil}}

      _other ->
        {:error, :out_of_contract}
    end
  catch
    _kind, _reason -> {:error, :out_of_contract}
  end

  @read ~w(Key IsTruncated NextContinuationToken)

  defp xml_event({:startElement, _uri, name, _qualified, _attributes}, _location, state) do
    name = List.to_string(name)
    if name in @read, do: %{state | in: name, text: []}, else: state
  end

  defp xml_event({:characters, chars}, _location, %{in: name} = state) when name != nil,
    do: %{state | text: [state.text, chars]}

  defp xml_event({:endElement, _uri, _name, _qualified}, _location, %{in: name} = state)
       when name != nil do
    text = :unicode.characters_to_binary(state.text)
    state = %{state | in: nil, text: []}

    case name do
      "Key" -> %{state | keys: [text | state.keys]}
      "IsTruncated" -> %{state | truncated: text}
      "NextContinuationToken" -> %{state | next: text}
    end
  end

  defp xml_event(_event, _location, state), do: state
end
