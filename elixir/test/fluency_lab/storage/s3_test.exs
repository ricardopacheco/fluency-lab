defmodule FluencyLab.Storage.S3Test do
  @moduledoc """
  O cliente do S3 com um `plug` no lugar do VersityGW: o pedido que sai (o caminho, a assinatura, o
  `Content-MD5`), os erros e a listagem. O de `:integration`, contra o VersityGW de testes, fica em
  `s3_integration_test.exs`.
  """
  # A configuração do cliente é global.
  use ExUnit.Case, async: false

  alias FluencyLab.Storage.S3

  @plug [plug: {Req.Test, __MODULE__}]
  @key "attempts/2026-11/T01-001/7.flac"

  # Responde com `status` e `body` e manda ao teste o pedido como chegou.
  defp serve(status \\ 200, body \\ "") do
    test = self()

    Req.Test.stub(__MODULE__, fn conn ->
      {:ok, request_body, conn} = Plug.Conn.read_body(conn)
      conn = Plug.Conn.fetch_query_params(conn)
      headers = Map.new(conn.req_headers)

      send(
        test,
        {:request, conn.method, conn.request_path, conn.query_params, headers, request_body}
      )

      Plug.Conn.send_resp(conn, status, body)
    end)
  end

  defp page_xml(keys, next) do
    contents = Enum.map_join(keys, &"<Contents><Key>#{&1}</Key><Size>10</Size></Contents>")

    truncated =
      if next,
        do:
          "<IsTruncated>true</IsTruncated><NextContinuationToken>#{next}</NextContinuationToken>",
        else: "<IsTruncated>false</IsTruncated>"

    ~s(<?xml version="1.0" encoding="UTF-8"?>) <>
      ~s(<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">) <>
      "<Name>fluency-lab-test</Name><Prefix>attempts/</Prefix>#{truncated}#{contents}" <>
      "</ListBucketResult>"
  end

  describe "o envio" do
    test "por caminho, assinado por inteiro e com o Content-MD5 do corpo" do
      body = "fLaC" <> :crypto.strong_rand_bytes(2048)
      serve()

      assert S3.put(@key, body, @plug) == :ok

      assert_received {:request, "PUT", "/fluency-lab-test/" <> @key, _query, headers, ^body}
      assert headers["content-md5"] == Base.encode64(:crypto.hash(:md5, body))

      assert headers["x-amz-content-sha256"] ==
               :sha256 |> :crypto.hash(body) |> Base.encode16(case: :lower)

      assert headers["authorization"] =~
               ~r"^AWS4-HMAC-SHA256 Credential=fluency-lab-test/\d{8}/us-east-1/s3/aws4_request,"

      assert headers["authorization"] =~
               "SignedHeaders=content-md5;host;x-amz-content-sha256;x-amz-date,"
    end

    test "o erro do S3 volta com o código HTTP, sem retentativa" do
      serve(400)
      assert S3.put(@key, "x", @plug) == {:error, {:status, 400}}
      assert_received {:request, "PUT", _, _, _, _}

      serve(503)
      assert S3.put(@key, "x", @plug) == {:error, {:status, 503}}
      assert_received {:request, "PUT", _, _, _, _}
      refute_received {:request, _, _, _, _, _}
    end

    test "o serviço fora do ar ou o tempo esgotado: o motivo do transporte" do
      for reason <- [:econnrefused, :timeout, :closed] do
        Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, reason))
        assert S3.put(@key, "x", @plug) == {:error, {:unavailable, reason}}
      end
    end

    test "nenhum erro carrega o corpo, que é a voz (regra 1)" do
      secret = "xqzvozdousuario"

      for stub <- [
            &Req.Test.transport_error(&1, :timeout),
            &Plug.Conn.send_resp(&1, 500, secret)
          ] do
        Req.Test.stub(__MODULE__, stub)
        assert {:error, reason} = S3.put(@key, "fLaC" <> secret, @plug)
        refute inspect(reason, limit: :infinity, printable_limit: :infinity) =~ secret
      end
    end
  end

  test "sem o endereço ou sem uma das credenciais, nada sai" do
    previous = Application.fetch_env!(:fluency_lab, S3)
    on_exit(fn -> Application.put_env(:fluency_lab, S3, previous) end)
    serve()

    for config <- [
          Keyword.delete(previous, :url),
          Keyword.put(previous, :access_key_id, ""),
          Keyword.delete(previous, :secret_access_key),
          []
        ] do
      Application.put_env(:fluency_lab, S3, config)

      assert S3.put(@key, "x", @plug) == {:error, :not_configured}
      assert S3.head_bucket(@plug) == {:error, :not_configured}
    end

    refute_received {:request, _, _, _, _, _}
  end

  describe "apagar e o bucket" do
    test "apagar é um DELETE na chave; o 204 é sucesso" do
      serve(204)
      assert S3.delete(@key, @plug) == :ok
      assert_received {:request, "DELETE", "/fluency-lab-test/" <> @key, _, _, ""}
    end

    test "o HEAD do bucket: 200 existe, 404 não" do
      serve(200)
      assert S3.head_bucket(@plug) == :ok
      assert_received {:request, "HEAD", "/fluency-lab-test", _, _, _}

      serve(404)
      assert S3.head_bucket(@plug) == {:error, {:status, 404}}
    end

    test "criar é um PUT no bucket; o que já existe volta como 409" do
      serve(200)
      assert S3.create_bucket(@plug) == :ok
      assert_received {:request, "PUT", "/fluency-lab-test", _, _, ""}

      serve(409)
      assert S3.create_bucket(@plug) == {:error, {:status, 409}}
    end
  end

  describe "a listagem" do
    test "uma página: as chaves em ordem e a marca da próxima" do
      keys = ["attempts/2026-11/T01-001/1.flac", "attempts/2026-11/T01-001/2.flac"]
      serve(200, page_xml(keys, "abc/d+e="))

      assert S3.list("attempts/", nil, @plug) == {:ok, %{keys: keys, next: "abc/d+e="}}
      assert_received {:request, "GET", "/fluency-lab-test", query, _, _}
      assert query == %{"list-type" => "2", "prefix" => "attempts/"}
    end

    test "a página seguinte leva a marca, e a última não tem próxima" do
      serve(200, page_xml(["attempts/2026-12/T01-001/3.flac"], nil))

      assert S3.list("attempts/", "abc/d+e=", @plug) ==
               {:ok, %{keys: ["attempts/2026-12/T01-001/3.flac"], next: nil}}

      assert_received {:request, "GET", "/fluency-lab-test", query, _, _}
      assert query["continuation-token"] == "abc/d+e="
    end

    test "o bucket vazio" do
      serve(200, page_xml([], nil))
      assert S3.list("attempts/", nil, @plug) == {:ok, %{keys: [], next: nil}}
    end

    test "uma resposta torta, ou com entidades, não se lê" do
      for body <- [
            "",
            "não é xml",
            "<ListBucketResult><IsTruncated>true</IsTruncated></ListBucketResult>",
            ~s(<?xml version="1.0"?><!DOCTYPE l [<!ENTITY a "aaaa"><!ENTITY b "&a;&a;&a;">]>) <>
              "<ListBucketResult><Contents><Key>&b;</Key></Contents></ListBucketResult>"
          ] do
        serve(200, body)
        assert S3.list("attempts/", nil, @plug) == {:error, :out_of_contract}, body
      end
    end

    test "o erro do S3 na listagem" do
      serve(404)
      assert S3.list("attempts/", nil, @plug) == {:error, {:status, 404}}
    end
  end
end
