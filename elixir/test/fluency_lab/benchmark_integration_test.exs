defmodule FluencyLab.BenchmarkIntegrationTest do
  @moduledoc """
  As gravações do roteiro contra o VersityGW de testes (`FluencyLab.S3Integration`): o envio, a listagem do
  prefixo `benchmark/`, a sobrescrita e a limpeza da subida, que não as toca.
  """
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.RecordingsFixtures, only: [audio: 1]
  import FluencyLab.S3Integration, only: [object: 1]

  alias FluencyLab.Benchmark
  alias FluencyLab.Recordings.Startup
  alias FluencyLab.Storage.S3

  @moduletag :integration

  setup {FluencyLab.S3Integration, :real_s3_with_own_bucket}

  test "guarda na chave da frase, lista pelo texto atual e sobrescreve" do
    [first, second | _] = Benchmark.sentences()
    assert Benchmark.recorded() == {:ok, MapSet.new()}

    assert Benchmark.save(first, audio("primeira")) == :ok
    assert S3.put("benchmark/#{second.id}/texto-antigo.flac", "fLaC") == :ok
    assert Benchmark.recorded() == {:ok, MapSet.new([first.id])}

    again = audio("de novo")
    assert Benchmark.save(first, again) == :ok
    assert object(first.key) == {:ok, again.flac}
  end

  test "a limpeza da subida não toca nas gravações do roteiro" do
    [first | _] = Benchmark.sentences()
    recording = audio("roteiro")
    assert Benchmark.save(first, recording) == :ok

    {result, _log} = with_log(fn -> Startup.run() end)

    assert {:ok, %{leftover: 0, foreign: 0}} = result
    assert object(first.key) == {:ok, recording.flac}
  end
end
