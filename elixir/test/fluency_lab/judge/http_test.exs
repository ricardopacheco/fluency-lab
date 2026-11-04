defmodule FluencyLab.Judge.HTTPTest do
  @moduledoc "O que o contrato não mostra em exemplo: regra 8, resposta torta, rede fora e sem retentativa."
  use ExUnit.Case, async: true

  alias FluencyLab.Judge.{HTTP, Hit, Status, Verdict}

  @version "2026.10.31-1"
  @other_version "2026.11.02-3"
  @plug {Req.Test, __MODULE__}
  @sha String.duplicate("0", 64)
  @other_sha String.duplicate("1", 64)
  @pack %{version: @version, content_sha256: @sha}

  @verdict %{
    "pack_version" => @version,
    "content_sha256" => @sha,
    "result" => "certo",
    "hits" => [],
    "review" => []
  }
  @hit %{
    "linter" => "LN-A-AN",
    "rule_id" => "R-ART-AN",
    "type" => "article",
    "span" => "a engineer",
    "start" => 4,
    "end" => 14
  }

  defp serve(status \\ 200, body) do
    Req.Test.stub(__MODULE__, fn conn ->
      conn |> Plug.Conn.put_status(status) |> Req.Test.json(body)
    end)
  end

  defp judge(answer \\ "I need to sleep.", pack \\ @pack) do
    HTTP.judge("W01-001", answer, pack, plug: @plug)
  end

  describe "o pacote (regra 8 da carga)" do
    test "com outra versão, um veredito não é entregue" do
      serve(%{@verdict | "pack_version" => @other_version})

      assert judge() ==
               {:error,
                {:pack_mismatch,
                 %{expected: @pack, got: %{version: @other_version, content_sha256: @sha}}}}
    end

    test "com a mesma versão e outro content_sha256, também não" do
      serve(%{@verdict | "content_sha256" => @other_sha})

      assert judge() ==
               {:error,
                {:pack_mismatch, %{expected: @pack, got: %{@pack | content_sha256: @other_sha}}}}
    end

    test "o app com outro conteúdo na mesma versão é o mesmo caso, do outro lado" do
      serve(@verdict)
      app = %{@pack | content_sha256: @other_sha}

      assert judge("I need to sleep.", app) ==
               {:error, {:pack_mismatch, %{expected: app, got: @pack}}}
    end

    test "um 404 de outro pacote fala do pacote, não do item" do
      serve(404, %{
        "pack_version" => @other_version,
        "content_sha256" => @sha,
        "error" => "unknown_item"
      })

      assert {:error, {:pack_mismatch, _}} = judge()

      serve(404, %{
        "pack_version" => @version,
        "content_sha256" => @other_sha,
        "error" => "unknown_item"
      })

      assert {:error, {:pack_mismatch, _}} = judge()
    end

    test "um 422 e um 413 de outro pacote também" do
      detail = [%{"loc" => ["body", "answer"], "type" => "missing", "msg" => "m"}]

      for {version, sha} <- [{@other_version, @sha}, {@version, @other_sha}] do
        serve(422, %{
          "pack_version" => version,
          "content_sha256" => sha,
          "error" => "invalid_request",
          "detail" => detail
        })

        assert {:error, {:pack_mismatch, _}} = judge()

        serve(413, %{
          "pack_version" => version,
          "content_sha256" => sha,
          "error" => "body_too_large"
        })

        assert {:error, {:pack_mismatch, _}} = judge()
      end
    end

    test "um 422 e um 413 sem pacote carregado valem como tais" do
      detail = [%{"loc" => ["body", "item_id"], "type" => "missing", "msg" => "m"}]

      serve(422, %{
        "pack_version" => nil,
        "content_sha256" => nil,
        "error" => "invalid_request",
        "detail" => detail
      })

      assert judge() == {:error, :invalid_request}

      serve(413, %{"pack_version" => nil, "content_sha256" => nil, "error" => "body_too_large"})
      assert judge() == {:error, :answer_too_long}
    end

    test "uma versão ou um content_sha256 fora do formato é resposta fora do contrato" do
      for body <- [
            %{@verdict | "pack_version" => "qualquer coisa"},
            %{@verdict | "content_sha256" => "curto"},
            %{@verdict | "content_sha256" => String.upcase(@other_sha <> "a")},
            Map.delete(@verdict, "content_sha256")
          ] do
        serve(body)
        assert judge() == {:error, :out_of_contract}
      end
    end

    test "a versão e o content_sha256 são null juntos, ou nenhum" do
      serve(%{@verdict | "content_sha256" => nil})
      assert judge() == {:error, :out_of_contract}

      serve(503, %{
        "pack_version" => nil,
        "content_sha256" => @sha,
        "error" => "no_pack",
        "problems" => ["p"]
      })

      assert judge() == {:error, :out_of_contract}

      serve(503, %{"pack_version" => nil, "error" => "no_pack", "problems" => ["p"]})
      assert judge() == {:error, :out_of_contract}
    end
  end

  describe "o 422 da resposta (docs/03, \"Gravação\")" do
    defp serve_detail(detail) do
      serve(422, %{
        "pack_version" => @version,
        "content_sha256" => @sha,
        "error" => "invalid_request",
        "detail" => detail
      })
    end

    test "o value_error em answer é a palavra que não é fala, seja qual for o msg" do
      serve_detail([%{"loc" => ["body", "answer"], "type" => "value_error", "msg" => "x"}])
      assert judge() == {:error, :answer_not_speech}
    end

    test "o limite da resposta vem antes da palavra" do
      serve_detail([
        %{"loc" => ["body", "answer"], "type" => "value_error", "msg" => "m"},
        %{"loc" => ["body", "answer"], "type" => "string_too_long", "msg" => "m"}
      ])

      assert judge() == {:error, :answer_too_long}
    end

    test "o value_error em outro campo, ou outro erro em answer, continua pedido inválido" do
      for entry <- [
            %{"loc" => ["body", "item_id"], "type" => "value_error", "msg" => "m"},
            %{"loc" => ["body", "answer"], "type" => "string_type", "msg" => "m"},
            %{"loc" => ["body", "answer"], "type" => "missing", "msg" => "m"}
          ] do
        serve_detail([entry])
        assert judge() == {:error, :invalid_request}
      end
    end
  end

  describe "resposta fora do contrato" do
    test "valor novo em result ou review vira erro, e nunca um átomo novo" do
      new_result = "resultado_novo_#{System.unique_integer([:positive])}"
      serve(%{@verdict | "result" => new_result})
      assert judge() == {:error, :out_of_contract}
      assert_raise ArgumentError, fn -> String.to_existing_atom(new_result) end

      new_review = "motivo_novo_#{System.unique_integer([:positive])}"
      serve(%{@verdict | "review" => ["conflito", new_review]})
      assert judge() == {:error, :out_of_contract}
      assert_raise ArgumentError, fn -> String.to_existing_atom(new_review) end
    end

    for {name, change} <- [
          {"sem result", {:delete, "result"}},
          {"sem hits", {:delete, "hits"}},
          {"sem review", {:delete, "review"}},
          {"sem versão", {:delete, "pack_version"}},
          {"versão null num veredito", {:put, %{"pack_version" => nil, "content_sha256" => nil}}},
          {"hits não é lista", {:put, %{"hits" => "x"}}},
          {"review não é lista", {:put, %{"review" => "x"}}}
        ] do
      test "200 #{name}" do
        body =
          case unquote(Macro.escape(change)) do
            {:delete, key} -> Map.delete(@verdict, key)
            {:put, fields} -> Map.merge(@verdict, fields)
          end

        serve(body)

        assert judge() == {:error, :out_of_contract}
      end
    end

    for {name, change} <- [
          {"sem span", %{"span" => nil}},
          {"linter não é texto", %{"linter" => 1}},
          {"start negativo", %{"start" => -1}},
          {"start não é inteiro", %{"start" => 1.5}},
          {"end antes do start", %{"end" => 3}}
        ] do
      test "achado #{name}: nenhum veredito parcial" do
        bad_hit = Map.merge(@hit, unquote(Macro.escape(change)))
        serve(%{@verdict | "hits" => [@hit, bad_hit]})

        assert judge() == {:error, :out_of_contract}
      end
    end

    test "um achado bom vira %Hit{}, e campo a mais não atrapalha" do
      serve(%{@verdict | "hits" => [Map.put(@hit, "novo", 1)]})

      assert {:ok, %Verdict{hits: [%Hit{span: "a engineer", start: 4, end: 14}]} = verdict} =
               judge()

      assert Verdict.pack(verdict) == @pack
    end

    test "um 404 de outra rota, sem o formato do contrato, não é item desconhecido" do
      serve(404, %{"detail" => "Not Found"})

      assert judge() == {:error, :out_of_contract}
    end

    test "status que o contrato não tem" do
      serve(500, %{
        "pack_version" => @version,
        "content_sha256" => @sha,
        "error" => "unknown_item"
      })

      assert judge() == {:error, :out_of_contract}
    end

    test "503 de julgamento com versão" do
      serve(503, %{
        "pack_version" => @version,
        "content_sha256" => @sha,
        "error" => "no_pack",
        "problems" => ["p"]
      })

      assert judge() == {:error, :out_of_contract}
    end

    test "422 sem detalhe" do
      serve(422, %{
        "pack_version" => @version,
        "content_sha256" => @sha,
        "error" => "invalid_request",
        "detail" => []
      })

      assert judge() == {:error, :out_of_contract}
    end

    test "corpo que não é JSON" do
      Req.Test.stub(__MODULE__, &Req.Test.text(&1, "Internal Server Error"))
      assert judge() == {:error, :out_of_contract}

      Req.Test.stub(__MODULE__, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, "{")
      end)

      assert judge() == {:error, :out_of_contract}
    end

    test "saúde e recarga com corpo torto" do
      ok = %{
        "status" => "ok",
        "pack_version" => @version,
        "content_sha256" => @sha,
        "judge_code_sha256" => @sha
      }

      for body <- [
            %{ok | "judge_code_sha256" => "curto"},
            %{ok | "content_sha256" => "curto"},
            %{ok | "status" => "novo"},
            %{ok | "pack_version" => nil},
            %{ok | "content_sha256" => nil},
            %{ok | "pack_version" => nil, "content_sha256" => nil},
            Map.put(ok, "problems", ["p"]),
            Map.delete(ok, "judge_code_sha256"),
            Map.delete(ok, "content_sha256"),
            %{}
          ] do
        serve(body)

        assert HTTP.health(plug: @plug) == {:error, :out_of_contract}
        assert HTTP.reload(plug: @plug) == {:error, :out_of_contract}
      end

      unavailable = %{ok | "status" => "unavailable"}

      for body <- [
            ok,
            Map.delete(unavailable, "pack_version"),
            Map.put(%{unavailable | "pack_version" => nil}, "problems", ["p"])
          ] do
        serve(503, body)
        assert HTTP.health(plug: @plug) == {:error, :out_of_contract}
      end

      serve(503, Map.put(unavailable, "problems", ["p"]))
      assert HTTP.health(plug: @plug) == {:error, :out_of_contract}

      serve(409, %{ok | "status" => "rejected"} |> Map.put("problems", []))
      assert HTTP.reload(plug: @plug) == {:error, :out_of_contract}
    end

    test "a saúde traz o pacote do serviço" do
      serve(%{
        "status" => "ok",
        "pack_version" => @version,
        "content_sha256" => @other_sha,
        "judge_code_sha256" => @sha
      })

      assert {:ok, %Status{} = status} = HTTP.health(plug: @plug)
      assert Status.pack(status) == %{version: @version, content_sha256: @other_sha}
    end

    test "recarga recusada sem nada carregado traz a versão e o content_sha256 null" do
      serve(409, %{
        "status" => "rejected",
        "pack_version" => nil,
        "content_sha256" => nil,
        "judge_code_sha256" => @sha,
        "problems" => ["p"]
      })

      assert {:error,
              {:rejected, %Status{pack_version: nil, content_sha256: nil, problems: ["p"]}}} =
               HTTP.reload(plug: @plug)
    end
  end

  describe "pedido que o cliente nem envia" do
    setup do
      Req.Test.stub(__MODULE__, fn _conn -> flunk("não devia chamar o serviço") end)
    end

    test "resposta com binário inválido" do
      assert judge(<<0xFF, "segredo">>) == {:error, :invalid_request}
    end

    test "argumento que não é texto" do
      assert judge(nil) == {:error, :invalid_request}
      assert judge(~c"charlist") == {:error, :invalid_request}
      assert judge("x", nil) == {:error, :invalid_request}
      assert HTTP.judge(nil, "x", @pack, plug: @plug) == {:error, :invalid_request}
      assert HTTP.judge("W01-001", "x", @version, plug: @plug) == {:error, :invalid_request}
    end
  end

  describe "serviço fora" do
    test "conexão recusada" do
      Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, :econnrefused))

      assert judge() == {:error, {:unavailable, :econnrefused}}
      assert HTTP.health(plug: @plug) == {:error, {:unavailable, :econnrefused}}
      assert HTTP.reload(plug: @plug) == {:error, {:unavailable, :econnrefused}}
    end

    test "sem retentativa: o POST e o GET vão uma vez só, mesmo em 503 ou erro de rede" do
      Req.Test.expect(__MODULE__, 1, &Req.Test.transport_error(&1, :timeout))
      assert judge() == {:error, {:unavailable, :timeout}}

      Req.Test.expect(__MODULE__, 1, &Req.Test.transport_error(&1, :closed))
      assert HTTP.health(plug: @plug) == {:error, {:unavailable, :closed}}

      Req.Test.expect(__MODULE__, 1, fn conn ->
        conn
        |> Plug.Conn.put_status(503)
        |> Req.Test.json(%{
          "pack_version" => nil,
          "content_sha256" => nil,
          "error" => "no_pack",
          "problems" => ["p"]
        })
      end)

      assert judge() == {:error, :no_pack}

      Req.Test.verify!(__MODULE__)
    end

    test "um servidor mudo estoura o tempo, numa conexão só" do
      test_pid = self()
      {:ok, listener} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
      {:ok, port} = :inet.port(listener)

      acceptor =
        spawn_link(fn ->
          accept = fn accept ->
            {:ok, socket} = :gen_tcp.accept(listener)
            send(test_pid, :connection)
            :inet.setopts(socket, active: true)
            accept.(accept)
          end

          accept.(accept)
        end)

      on_exit(fn -> Process.exit(acceptor, :kill) end)

      {elapsed, result} =
        :timer.tc(
          fn -> HTTP.judge("W01-001", "x", @pack, base_url: "http://127.0.0.1:#{port}") end,
          :millisecond
        )

      assert result == {:error, {:unavailable, :timeout}}
      assert elapsed in 400..2000
      assert_received :connection
      refute_received :connection
    end
  end
end
