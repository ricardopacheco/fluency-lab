defmodule FluencyLab.Benchmark do
  @moduledoc """
  O roteiro do benchmark de transcrição (docs/07, itens 8 e 62): as 119 frases que o usuário grava no app, lidas
  exatamente como estão, inclusive com os erros, para escolher os modelos com as gravações dele. Não é treino:
  nada aqui cria tentativa nem conta para o estudo.

  ## As frases

  Vêm de `priv/benchmark.jsonl`, a cópia que o `python/fluency/golden_set/render.py` gera das frases com
  `stt_risk` de `data/golden-set/items.jsonl`, na mesma ordem, porque o build do Docker só enxerga `elixir/`.
  São lidas ao compilar, e um teste confere a cópia com a fonte.

  ## As gravações

  Ficam no bucket do banco (`FluencyLab.Storage`), em `benchmark/<ID>/<sha256 do texto>.flac`, com o sha256 em
  hexadecimal minúsculo do texto em UTF-8, sem manifesto. Se o texto de uma frase muda, só ela volta a faltar,
  e o objeto do texto antigo é ignorado. Regravar sobrescreve a mesma chave. A limpeza da subida só olha
  `attempts/` (`FluencyLab.Recordings.Startup`), então nunca toca nestas.
  """

  alias FluencyLab.Audio
  alias FluencyLab.Storage

  @prefix "benchmark/"
  @path Path.expand("../../priv/benchmark.jsonl", __DIR__)
  @external_resource @path

  @sentences (for line <- @path |> File.read!() |> String.split("\n", trim: true) do
                %{"id" => id, "text" => text} = Jason.decode!(line)
                hash = :sha256 |> :crypto.hash(text) |> Base.encode16(case: :lower)
                %{id: id, text: text, key: "#{@prefix}#{id}/#{hash}.flac"}
              end)

  @type sentence :: %{id: String.t(), text: String.t(), key: String.t()}

  @doc "As frases, na ordem do roteiro, cada uma com a chave da gravação dela."
  @spec sentences() :: [sentence()]
  def sentences, do: @sentences

  @doc """
  Os IDs das frases já gravadas com o texto atual: `{:ok, MapSet}`, ou `{:error, motivo}`, com o erro do
  `FluencyLab.Storage`.
  """
  @spec recorded() :: {:ok, MapSet.t(String.t())} | {:error, Storage.error()}
  def recorded, do: recorded(nil, MapSet.new())

  defp recorded(continuation, keys) do
    with {:ok, %{keys: page, next: next}} <- Storage.list(@prefix, continuation) do
      keys = MapSet.union(keys, MapSet.new(page))

      if next,
        do: recorded(next, keys),
        else: {:ok, MapSet.new(for sentence <- @sentences, sentence.key in keys, do: sentence.id)}
    end
  end

  @doc "Guarda a gravação da frase na chave dela, sobrescrevendo a anterior: `:ok` ou o erro do `Storage`."
  @spec save(sentence(), Audio.t()) :: :ok | {:error, Storage.error()}
  def save(%{key: key}, %Audio{flac: flac}), do: Storage.put(key, flac)
end
