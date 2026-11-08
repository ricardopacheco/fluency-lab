defmodule FluencyLab.BenchmarkTest do
  @moduledoc """
  O roteiro do benchmark: a cópia de `priv/benchmark.jsonl` confere com a fonte da verdade,
  `data/golden-set/items.jsonl`, e as gravadas saem da listagem do S3, com o `Storage` no Mox.
  """
  use ExUnit.Case, async: true

  import FluencyLab.RecordingsFixtures, only: [audio: 0]
  import Mox

  alias FluencyLab.Benchmark
  alias FluencyLab.Storage

  setup :verify_on_exit!

  @items Path.expand("../../../data/golden-set/items.jsonl", __DIR__)

  defp sha256(text), do: :sha256 |> :crypto.hash(text) |> Base.encode16(case: :lower)

  defp key(id), do: Enum.find(Benchmark.sentences(), &(&1.id == id)).key

  describe "as frases" do
    test "são as de stt_risk de data/golden-set/items.jsonl, na mesma ordem, com o texto exato" do
      source =
        for line <- @items |> File.read!() |> String.split("\n", trim: true),
            item = Jason.decode!(line),
            item["stt_risk"] == true,
            do: %{id: item["id"], text: item["text"]}

      assert Enum.map(Benchmark.sentences(), &Map.take(&1, [:id, :text])) == source
      assert length(source) == 119
    end

    test "a chave é benchmark/<ID>/<sha256 do texto>.flac" do
      [first | _] = Benchmark.sentences()

      assert first.id == "GS-001"
      assert first.text == "He work from home on Fridays."
      assert first.key == "benchmark/GS-001/#{sha256(first.text)}.flac"
    end
  end

  describe "recorded/0" do
    test "conta só as chaves do texto atual, em todas as páginas" do
      expect(Storage.Mock, :list, fn "benchmark/", nil ->
        {:ok,
         %{keys: [key("GS-001"), "benchmark/GS-002/#{sha256("texto antigo")}.flac"], next: "p2"}}
      end)

      expect(Storage.Mock, :list, fn "benchmark/", "p2" ->
        {:ok, %{keys: [key("GS-003"), "benchmark/GS-999/x.flac"], next: nil}}
      end)

      assert Benchmark.recorded() == {:ok, MapSet.new(["GS-001", "GS-003"])}
    end

    test "devolve o erro do Storage" do
      expect(Storage.Mock, :list, fn "benchmark/", nil -> {:error, :not_configured} end)

      assert Benchmark.recorded() == {:error, :not_configured}
    end
  end

  describe "save/2" do
    test "guarda o FLAC na chave da frase, e o erro do Storage volta como está" do
      %{flac: flac} = audio = audio()
      [%{key: key} = sentence | _] = Benchmark.sentences()

      expect(Storage.Mock, :put, fn ^key, ^flac -> :ok end)
      assert Benchmark.save(sentence, audio) == :ok

      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:status, 404}} end)
      assert Benchmark.save(sentence, audio) == {:error, {:status, 404}}
    end
  end
end
