defmodule FluencyLab.Judge.PrivacyTest do
  @moduledoc """
  A resposta do usuário não sai do cliente num retorno inspecionado nem num log, mesmo se o serviço
  a devolver em todos os campos de texto. O `span` é a própria fala: chega à tela, mas não ao `inspect`.
  """
  # O nível do Logger é global, e aqui ele desce a :debug para pegar qualquer log de qualquer camada.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  require Logger

  alias FluencyLab.Judge.{HTTP, Hit, Verdict}

  @version "2026.10.31-1"
  @sha String.duplicate("0", 64)
  @pack %{version: @version, content_sha256: @sha}
  @plug {Req.Test, __MODULE__}
  @secret "xqzsegredodousuario"

  setup do
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)
  end

  @hit %{
    "linter" => "LN-A-AN",
    "rule_id" => "R-ART-AN",
    "type" => "article",
    "span" => @secret,
    "start" => 0,
    "end" => 19
  }

  # O que o serviço faria de pior: repetir a resposta em todo campo de texto de cada corpo.
  @echoes [
    {"veredito com a fala no span", 200,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "result" => "errado",
       "hits" => [@hit],
       "review" => []
     }},
    {"result com a fala", 200,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "result" => @secret,
       "hits" => [],
       "review" => []
     }},
    {"review com a fala", 200,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "result" => "certo",
       "hits" => [],
       "review" => [@secret]
     }},
    {"achado torto com a fala", 200,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "result" => "errado",
       "hits" => [%{"span" => @secret}],
       "review" => []
     }},
    {"versão com a fala", 200,
     %{
       "pack_version" => @secret,
       "content_sha256" => @sha,
       "result" => "certo",
       "hits" => [],
       "review" => []
     }},
    {"content_sha256 com a fala", 200,
     %{
       "pack_version" => @version,
       "content_sha256" => @secret,
       "result" => "certo",
       "hits" => [],
       "review" => []
     }},
    {"item desconhecido com a fala", 404,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "error" => "unknown_item",
       "answer" => @secret
     }},
    {"sem pacote com a fala em problems", 503,
     %{
       "pack_version" => nil,
       "content_sha256" => nil,
       "error" => "no_pack",
       "problems" => [@secret]
     }},
    {"pedido inválido com a fala no detalhe", 422,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "error" => "invalid_request",
       "detail" => [
         %{"loc" => ["body", @secret], "type" => @secret, "msg" => @secret, "input" => @secret}
       ]
     }},
    {"corpo grande com a fala", 413,
     %{
       "pack_version" => @version,
       "content_sha256" => @sha,
       "error" => "body_too_large",
       "answer" => @secret
     }},
    {"status estranho com a fala", 500, %{"detail" => @secret}}
  ]

  for {name, status, body} <- @echoes do
    test "o serviço devolve: #{name}" do
      Req.Test.stub(__MODULE__, fn conn ->
        conn
        |> Plug.Conn.put_status(unquote(status))
        |> Req.Test.json(unquote(Macro.escape(body)))
      end)

      assert_private(fn -> HTTP.judge("W01-001", @secret, @pack, plug: @plug) end)
    end
  end

  test "o serviço devolve a fala fora de JSON" do
    Req.Test.stub(__MODULE__, &Req.Test.text(&1, @secret))
    assert_private(fn -> HTTP.judge("W01-001", @secret, @pack, plug: @plug) end)

    Req.Test.stub(__MODULE__, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, "{" <> @secret)
    end)

    assert_private(fn -> HTTP.judge("W01-001", @secret, @pack, plug: @plug) end)
  end

  test "o serviço está fora" do
    Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, :econnrefused))

    assert_private(fn -> HTTP.judge("W01-001", @secret, @pack, plug: @plug) end)
  end

  test "a resposta com binário inválido ou de outro tipo volta como erro, sem exceção" do
    assert_private(fn ->
      HTTP.judge("W01-001", <<0xFF, @secret::binary>>, @pack, plug: @plug)
    end)

    assert_private(fn ->
      HTTP.judge("W01-001", String.to_charlist(@secret), @pack, plug: @plug)
    end)
  end

  test "o span chega a quem chama, mas não ao inspect" do
    hit = %Hit{linter: "L", rule_id: "R", type: "t", span: @secret, start: 0, end: 19}

    verdict = %Verdict{
      result: :errado,
      hits: [hit],
      review: [],
      pack_version: @version,
      content_sha256: @sha
    }

    assert hit.span == @secret
    refute inspect(hit) =~ @secret
    refute inspect(verdict) =~ @secret
    refute inspect({:ok, verdict}, limit: :infinity, printable_limit: :infinity) =~ @secret
  end

  defp assert_private(fun) do
    log =
      capture_log([level: :debug], fn ->
        Logger.debug("sentinela do log")
        result = fun.()
        refute inspect(result, limit: :infinity, printable_limit: :infinity) =~ @secret
      end)

    assert log =~ "sentinela do log"
    refute log =~ @secret
  end
end
