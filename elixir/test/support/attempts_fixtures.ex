defmodule FluencyLab.AttemptsFixtures do
  @moduledoc """
  O que `FluencyLab.Attempts.record_attempt/2` recebe. Os vereditos são escritos à mão, como os que
  `FluencyLab.Judge` devolve: nesta camada, o serviço não entra.

  Onde se pede um pacote, vale o mapa `%{version, content_sha256}` ou só a versão. Só com a versão, o
  `content_sha256` é inventado: serve à sessão sem banco e aos casos de outro pacote. Para gravar, use
  `loaded_pack/0`, o pacote que está no banco.
  """

  alias FluencyLab.Attempts.Transcripts
  alias FluencyLab.Content
  alias FluencyLab.Content.Load
  alias FluencyLab.Judge.{Hit, Verdict}

  @invented_sha256 String.duplicate("f", 64)

  @doc "O pacote carregado agora no banco de teste, como `FluencyLab.Judge.pack()`."
  def loaded_pack, do: Content.current_load() |> Load.pack()

  @doc "Um pacote: o mapa como está, ou a versão com um `content_sha256` inventado."
  def pack_of(%{version: _, content_sha256: _} = pack),
    do: Map.take(pack, [:version, :content_sha256])

  def pack_of(version) when is_binary(version),
    do: %{version: version, content_sha256: @invented_sha256}

  @doc "Um veredito do pacote `pack` (veja o módulo). Opções: `:hits` e `:review`."
  def verdict(result, pack, opts \\ []) do
    %{version: version, content_sha256: sha} = pack_of(pack)

    %Verdict{
      result: result,
      hits: Keyword.get(opts, :hits, []),
      review: Keyword.get(opts, :review, []),
      pack_version: version,
      content_sha256: sha
    }
  end

  def hit(rule_id, span \\ "she work") do
    %Hit{
      linter: "LN-#{rule_id}",
      rule_id: rule_id,
      type: "agreement",
      span: span,
      start: 0,
      end: String.length(span)
    }
  end

  @doc """
  Os atributos de uma gravação em que as duas transcrições dão `result`, com vereditos do pacote `pack`.
  `overrides` passa por cima: `proof_result: :certo` faz as transcrições divergirem.
  """
  def attempt_attrs(item_id, result, pack, overrides \\ []) do
    overrides = Map.new(overrides)
    {proof_result, overrides} = Map.pop(overrides, :proof_result, result)

    Map.merge(
      %{
        item_id: item_id,
        verdict: verdict(result, pack),
        proof_verdict: verdict(proof_result, pack),
        transcripts: %Transcripts{display: "I need to sleep.", proof: "I need to sleep."},
        speech_origin: :fake,
        speech_model: "fake"
      },
      overrides
    )
  end
end
