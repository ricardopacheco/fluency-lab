defmodule FluencyLab.Judge.ContractTest do
  @moduledoc """
  Cada exemplo de `data/contracts/judge/v1.json` passa pelo cliente real, com um plug servindo a
  resposta do contrato. Um caso, um campo ou um valor novo no contrato faz este teste falhar.
  """
  use ExUnit.Case, async: true

  alias FluencyLab.Judge.{HTTP, Hit, Status, Verdict}
  alias FluencyLab.JudgeContract

  @pack JudgeContract.sample_pack()
  @plug {Req.Test, __MODULE__}

  for example <- JudgeContract.examples() do
    test "exemplo: #{example["name"]}" do
      example = unquote(Macro.escape(example))
      test_pid = self()

      Req.Test.stub(__MODULE__, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(test_pid, {:request, conn.method, conn.request_path, body})

        conn
        |> Plug.Conn.put_status(example["status"])
        |> Req.Test.json(example["response"])
      end)

      result = JudgeContract.call(example, @pack, plug: @plug)

      assert JudgeContract.mask(result) == JudgeContract.expected(example, @pack)

      assert_received {:request, method, path, body}
      assert {method, path} == {example["method"], example["path"]}

      if example["path"] == "/v1/judge" and JudgeContract.client_can_send?(example) do
        assert Jason.decode!(body) == example["request"]
      end
    end
  end

  # Regra 8 da carga: a mesma versão com outro conteúdo é outro pacote, e o veredito não passa.
  for example <- JudgeContract.examples(),
      example["path"] == "/v1/judge",
      example["response"]["pack_version"] != nil do
    test "exemplo com outro conteúdo na mesma versão: #{example["name"]}" do
      example = unquote(Macro.escape(example))
      app = %{@pack | content_sha256: String.duplicate("1", 64)}

      Req.Test.stub(__MODULE__, fn conn ->
        conn
        |> Plug.Conn.put_status(example["status"])
        |> Req.Test.json(example["response"])
      end)

      assert JudgeContract.call(example, app, plug: @plug) ==
               {:error, {:pack_mismatch, %{expected: app, got: @pack}}}
    end
  end

  describe "o que o cliente conhece do contrato" do
    setup do
      %{contract: JudgeContract.load()}
    end

    test "é a versão 1, com as chaves de sempre", %{contract: contract} do
      assert contract["contract"] == "judge"
      assert contract["version"] == 1

      assert contract |> Map.keys() |> Enum.sort() ==
               ~w(contract description examples fields limits states values version volatile)
    end

    test "os estados e os grupos de campos", %{contract: contract} do
      assert contract["states"] |> Map.keys() |> Enum.sort() ==
               ~w(current_altered loaded no_pack)

      assert contract["fields"] |> Map.keys() |> Enum.sort() ==
               ~w(error hit judged request status)
    end

    test "os campos do julgamento, do achado e do estado são os dos structs", %{
      contract: contract
    } do
      fields = contract["fields"]

      assert sorted_keys(fields["judged"]) == struct_keys(Verdict)
      assert sorted_keys(fields["hit"]) == struct_keys(Hit)
      assert sorted_keys(fields["status"]) == struct_keys(Status)
      assert sorted_keys(fields["request"]) == ~w(answer item_id)

      assert sorted_keys(fields["error"]) ==
               ~w(content_sha256 detail error pack_version problems)
    end

    test "os formatos voláteis são os que o cliente confere", %{contract: contract} do
      volatile = contract["volatile"]

      assert volatile["pack_version"] == "^\\d{4}\\.\\d{2}\\.\\d{2}-\\d+$"
      assert volatile["content_sha256"] == "^[0-9a-f]{64}$"
      assert volatile["judge_code_sha256"] == "^[0-9a-f]{64}$"
    end

    test "todo valor de result vira o átomo certo", %{contract: contract} do
      assert Enum.sort(contract["values"]["result"]) ==
               JudgeContract.results() |> Map.keys() |> Enum.sort()

      for value <- contract["values"]["result"] do
        serve_verdict(%{"result" => value})

        assert {:ok, %Verdict{result: result}} = HTTP.judge("W01-001", "x", @pack, plug: @plug)
        assert result == JudgeContract.results()[value]
      end
    end

    test "todo valor de review vira o átomo certo", %{contract: contract} do
      assert Enum.sort(contract["values"]["review"]) ==
               JudgeContract.reviews() |> Map.keys() |> Enum.sort()

      for value <- contract["values"]["review"] do
        serve_verdict(%{"review" => [value]})

        assert {:ok, %Verdict{review: [review]}} =
                 HTTP.judge("W01-001", "x", @pack, plug: @plug)

        assert review == JudgeContract.reviews()[value]
      end
    end
  end

  defp serve_verdict(fields) do
    body =
      Map.merge(
        %{
          "pack_version" => @pack.version,
          "content_sha256" => @pack.content_sha256,
          "result" => "certo",
          "hits" => [],
          "review" => []
        },
        fields
      )

    Req.Test.stub(__MODULE__, &Req.Test.json(&1, body))
  end

  defp sorted_keys(map), do: map |> Map.keys() |> Enum.sort()

  defp struct_keys(module) do
    module.__struct__()
    |> Map.from_struct()
    |> Map.keys()
    |> Enum.map(&to_string/1)
    |> Enum.sort()
  end
end
