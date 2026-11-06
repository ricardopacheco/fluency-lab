defmodule FluencyLab.S3Integration do
  @moduledoc """
  O que os testes de `:integration` do S3 repetem: o cliente de verdade no lugar do Mox, contra o VersityGW de
  testes, com o endereço e as chaves fixas de `config/test.exs` (`127.0.0.1:8004`), e um bucket só do teste,
  criado no `setup` e esvaziado e apagado no fim, porque o sandbox reaproveita os números das tentativas.

  O VersityGW de testes sobe da raiz do repositório, com as mesmas chaves:

      mkdir -p tmp/elixir-test/s3
      bin/mise-local exec -- sh -c 'ROOT_ACCESS_KEY_ID=fluency-lab-test ROOT_SECRET_ACCESS_KEY=fluency-lab-test-secret exec versitygw --port 127.0.0.1:8004 --quiet posix --fsync --nometa tmp/elixir-test/s3'
  """

  import ExUnit.Assertions
  import ExUnit.Callbacks, only: [on_exit: 1]

  alias FluencyLab.Storage
  alias FluencyLab.Storage.S3

  @doc "Para `setup`: o `Storage.S3` com um bucket novo, só deste teste. Devolve `%{bucket: nome}`."
  def real_s3_with_own_bucket(_context) do
    previous = Application.fetch_env!(:fluency_lab, Storage)
    bucket = "fluency-lab-test-#{System.unique_integer([:positive])}"
    Application.put_env(:fluency_lab, Storage, impl: S3, bucket: bucket)

    assert S3.create_bucket() == :ok,
           "o VersityGW de testes não respondeu em 127.0.0.1:8004 (veja FluencyLab.S3Integration)"

    on_exit(fn ->
      Application.put_env(:fluency_lab, Storage, impl: S3, bucket: bucket)
      {:ok, %{keys: keys}} = S3.list("", nil, params: ["max-keys": "1000"])
      Enum.each(keys, &(:ok = S3.delete(&1)))
      assert {:ok, %{status: 204}} = request(method: :delete, url: "/" <> bucket)
      Application.put_env(:fluency_lab, Storage, previous)
    end)

    %{bucket: bucket}
  end

  @doc "Os bytes guardados em `key`, no bucket do teste, ou `{:error, status}`."
  def object(key) do
    case request(method: :get, url: "/#{Storage.bucket()}/#{key}") do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status}} -> {:error, status}
    end
  end

  # Um pedido assinado com as chaves de teste, para o que o cliente não faz: ler um objeto e apagar o bucket.
  defp request(options) do
    config = Application.fetch_env!(:fluency_lab, S3)

    [
      base_url: config[:url],
      aws_sigv4: [
        access_key_id: config[:access_key_id],
        secret_access_key: config[:secret_access_key],
        service: :s3
      ],
      retry: false,
      decode_body: false
    ]
    |> Req.new()
    |> Req.request(options)
  end
end
