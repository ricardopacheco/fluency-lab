defmodule FluencyLab.JudgeTest do
  use ExUnit.Case, async: true

  import Mox

  alias FluencyLab.Judge
  alias FluencyLab.JudgeContract

  setup :verify_on_exit!

  @pack JudgeContract.sample_pack()

  test "o contexto passa cada exemplo do contrato pela implementação configurada" do
    for example <- JudgeContract.examples() do
      expected = JudgeContract.expected(example, @pack)

      case example["path"] do
        "/v1/judge" ->
          expect(Judge.Mock, :judge, fn "W01-001", "resposta", @pack -> expected end)
          assert Judge.judge("W01-001", "resposta", @pack) == expected

        "/v1/health" ->
          expect(Judge.Mock, :health, fn -> expected end)
          assert Judge.health() == expected

        "/v1/reload" ->
          expect(Judge.Mock, :reload, fn -> expected end)
          assert Judge.reload() == expected
      end
    end
  end

  test "o pacote vai inteiro à implementação: a mesma versão com outro conteúdo é outro pacote" do
    other = %{@pack | content_sha256: String.duplicate("1", 64)}
    mismatch = {:error, {:pack_mismatch, %{expected: other, got: @pack}}}

    expect(Judge.Mock, :judge, fn "W01-001", "resposta", ^other -> mismatch end)

    assert Judge.judge("W01-001", "resposta", other) == mismatch
  end

  test "fora dos testes, a implementação é o cliente HTTP" do
    config = Path.expand("../../config/config.exs", __DIR__)

    for env <- [:dev, :prod] do
      assert Config.Reader.read!(config, env: env)[:fluency_lab][Judge][:impl] == Judge.HTTP
    end
  end
end
