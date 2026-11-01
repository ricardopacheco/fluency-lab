defmodule FluencyLab.Judge.IntegrationTest do
  @moduledoc """
  Os pedidos do contrato contra o serviço real, em `JUDGE_URL`.

  Roda os exemplos do estado em que o serviço está. `JUDGE_STATE` diz qual é: `loaded` por padrão,
  `no_pack` com o serviço sem pacote válido e `current_altered` depois de alterar um arquivo do
  pacote para onde o `current` aponta.
  """
  use ExUnit.Case, async: false

  alias FluencyLab.Judge.{HTTP, Status, Verdict}
  alias FluencyLab.JudgeContract

  @moduletag :integration

  @state System.get_env("JUDGE_STATE", "loaded")

  setup_all do
    version =
      case HTTP.health() do
        {:ok, %Status{pack_version: version}} -> version
        {:error, {:no_pack, %Status{}}} -> JudgeContract.sample_version()
      end

    %{version: version}
  end

  test "JUDGE_STATE é um estado do contrato" do
    assert Map.has_key?(JudgeContract.load()["states"], @state)
  end

  for example <- JudgeContract.examples(), example["state"] == @state do
    test "exemplo: #{example["name"]}", %{version: version} do
      example = unquote(Macro.escape(example))

      result = JudgeContract.call(example, version, forward_if_needed(example))

      assert JudgeContract.mask(result) == JudgeContract.expected(example, version)
    end
  end

  if @state == "loaded" do
    test "a resposta da regra 8 com o serviço de verdade" do
      assert {:error, {:pack_mismatch, %{expected: "1999.01.01-1", got: got}}} =
               HTTP.judge("W01-001", "I need to sleep.", "1999.01.01-1")

      assert Verdict.pack_version?(got)
    end

    test "uma conexão parada além do keep-alive do uvicorn (5 s) não vira erro", %{
      version: version
    } do
      assert {:ok, %Verdict{}} = HTTP.judge("W01-001", "I need to sleep.", version)
      Process.sleep(6_000)
      assert {:ok, %Verdict{}} = HTTP.judge("W01-001", "I need to sleep.", version)
    end
  end

  # O cliente nunca monta estes pedidos (campo a mais, sem a resposta, corpo enorme). Um plug os leva
  # ao serviço como estão, e o que volta passa pelo cliente como qualquer resposta.
  defp forward_if_needed(example) do
    if JudgeContract.client_can_send?(example) do
      []
    else
      [plug: fn conn -> forward(conn, example) end]
    end
  end

  defp forward(conn, example) do
    body =
      case example do
        %{"raw_body_bytes" => bytes} -> String.duplicate("x", bytes)
        %{"request" => request} -> Jason.encode!(request)
      end

    response =
      Req.post!(
        url: Application.fetch_env!(:fluency_lab, HTTP)[:base_url] <> example["path"],
        body: body,
        headers: [content_type: "application/json"],
        retry: false,
        decode_body: false
      )

    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(response.status, response.body)
  end
end
