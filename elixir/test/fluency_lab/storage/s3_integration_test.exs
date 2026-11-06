defmodule FluencyLab.Storage.S3IntegrationTest do
  @moduledoc """
  O cliente contra o VersityGW de testes (`FluencyLab.S3Integration`): a assinatura aceita, o `Content-MD5`
  conferido pelo S3, a sobrescrita, o apagar, a listagem em páginas e os erros que ele responde.
  """
  use ExUnit.Case, async: false

  import FluencyLab.S3Integration, only: [object: 1]

  alias FluencyLab.Storage.S3

  @moduletag :integration

  setup {FluencyLab.S3Integration, :real_s3_with_own_bucket}

  @key "attempts/2026-11/T01-001/7.flac"

  test "o envio guarda os mesmos bytes, e outro envio na mesma chave sobrescreve" do
    first = "fLaC" <> :crypto.strong_rand_bytes(4096)
    assert S3.put(@key, first) == :ok
    assert object(@key) == {:ok, first}

    second = "fLaC" <> :crypto.strong_rand_bytes(100)
    assert S3.put(@key, second) == :ok
    assert object(@key) == {:ok, second}
  end

  test "um Content-MD5 que não confere é recusado pelo S3, e nada fica" do
    wrong = Base.encode64(:crypto.hash(:md5, "outro corpo"))

    assert S3.put(@key, "fLaC corpo", headers: [content_md5: wrong]) == {:error, {:status, 400}}
    assert object(@key) == {:error, 404}
  end

  test "apagar tira o objeto, e apagar o que não existe também é :ok" do
    assert S3.put(@key, "x") == :ok
    assert S3.delete(@key) == :ok
    assert object(@key) == {:error, 404}
    assert S3.delete(@key) == :ok
  end

  test "a listagem vem em páginas, com o prefixo" do
    keys = for id <- 1..3, do: "attempts/2026-11/T01-001/#{id}.flac"
    Enum.each(keys, &(:ok = S3.put(&1, "x")))
    assert S3.put("review/x.json", "{}") == :ok

    assert {:ok, %{keys: first, next: next}} =
             S3.list("attempts/", nil, params: ["max-keys": "2"])

    assert is_binary(next)
    assert {:ok, %{keys: rest, next: nil}} = S3.list("attempts/", next, params: ["max-keys": "2"])
    assert first ++ rest == keys
  end

  test "o bucket: o HEAD, o 409 de um que já existe e o 404 de um que não existe" do
    assert S3.head_bucket() == :ok
    assert S3.create_bucket() == {:error, {:status, 409}}

    previous = Application.fetch_env!(:fluency_lab, FluencyLab.Storage)

    Application.put_env(
      :fluency_lab,
      FluencyLab.Storage,
      Keyword.put(previous, :bucket, "fluency-lab-test-nenhum")
    )

    assert S3.head_bucket() == {:error, {:status, 404}}
    assert S3.put(@key, "x") == {:error, {:status, 404}}
    Application.put_env(:fluency_lab, FluencyLab.Storage, previous)
  end

  test "com outras chaves, o S3 recusa a assinatura" do
    previous = Application.fetch_env!(:fluency_lab, S3)
    on_exit(fn -> Application.put_env(:fluency_lab, S3, previous) end)
    Application.put_env(:fluency_lab, S3, Keyword.put(previous, :secret_access_key, "errada"))

    assert S3.put(@key, "x") == {:error, {:status, 403}}
  end

  test "o S3 fora do ar: o motivo do transporte" do
    previous = Application.fetch_env!(:fluency_lab, S3)
    on_exit(fn -> Application.put_env(:fluency_lab, S3, previous) end)
    Application.put_env(:fluency_lab, S3, Keyword.put(previous, :url, "http://127.0.0.1:1"))

    assert S3.put(@key, "x") == {:error, {:unavailable, :econnrefused}}
  end
end
