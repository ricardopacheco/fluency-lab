defmodule FluencyLab.Judge.IntegrationTest do
  @moduledoc """
  Os pedidos do contrato contra o serviço real, em `JUDGE_URL`.

  Roda os exemplos do estado em que o serviço está. `JUDGE_STATE` diz qual é: `loaded` por padrão,
  `no_pack` com o serviço sem pacote válido e `current_altered` depois de alterar um arquivo do
  pacote para onde o `current` aponta.

  A recarga de um pacote bom só roda se o `current` do disco já for o pacote do serviço, pela versão e pelo
  `content_sha256`: senão, ela trocaria o pacote dele no meio dos testes, e o teste é pulado com a razão.
  """
  use ExUnit.Case, async: false

  alias FluencyLab.Judge.{HTTP, Status, Verdict}
  alias FluencyLab.{JudgeContract, JudgeIntegration}

  @moduletag :integration

  @state System.get_env("JUDGE_STATE", "loaded")

  # Decidido ao compilar, porque o ExUnit só pula pelo que a tag diz antes de rodar. Fora do
  # `--include integration`, o arquivo compila sem chamar o serviço.
  @reload_skip if(JudgeIntegration.included?(), do: JudgeIntegration.reload_skip_reason())

  setup_all do
    pack =
      case HTTP.health() do
        {:ok, %Status{} = status} -> Status.pack(status)
        {:error, {:no_pack, %Status{}}} -> JudgeContract.sample_pack()
      end

    %{pack: pack}
  end

  test "JUDGE_STATE é um estado do contrato" do
    assert Map.has_key?(JudgeContract.load()["states"], @state)
  end

  for example <- JudgeContract.examples(), example["state"] == @state do
    if example["path"] == "/v1/reload" and example["status"] == 200 and @reload_skip do
      @tag skip: @reload_skip
    end

    test "exemplo: #{example["name"]}", %{pack: pack} do
      example = unquote(Macro.escape(example))

      result = JudgeContract.call(example, pack, forward_if_needed(example))

      assert JudgeContract.mask(result) == JudgeContract.expected(example, pack)
    end
  end

  if @state == "loaded" do
    test "a resposta da regra 8 com o serviço de verdade", %{pack: pack} do
      other_version = %{pack | version: "1999.01.01-1"}

      assert {:error, {:pack_mismatch, %{expected: ^other_version, got: ^pack}}} =
               HTTP.judge("W01-001", "I need to sleep.", other_version)

      assert Verdict.pack_version?(pack.version)
    end

    test "a mesma versão com outro conteúdo também é recusada", %{pack: pack} do
      other_content = %{pack | content_sha256: String.duplicate("0", 64)}

      assert {:error, {:pack_mismatch, %{expected: ^other_content, got: ^pack}}} =
               HTTP.judge("W01-001", "I need to sleep.", other_content)
    end

    test "uma conexão parada além do keep-alive do uvicorn (5 s) não vira erro", %{pack: pack} do
      assert {:ok, %Verdict{}} = HTTP.judge("W01-001", "I need to sleep.", pack)
      Process.sleep(6_000)
      assert {:ok, %Verdict{}} = HTTP.judge("W01-001", "I need to sleep.", pack)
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
