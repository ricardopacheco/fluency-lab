defmodule FluencyLab.AttemptsFixtures do
  @moduledoc """
  O que `FluencyLab.Attempts.record_attempt/2` recebe. Os vereditos são escritos à mão, como os que
  `FluencyLab.Judge` devolve: nesta camada, o serviço não entra.
  """

  alias FluencyLab.Attempts.Transcripts
  alias FluencyLab.Judge.{Hit, Verdict}

  @doc "Um veredito na versão `version`. Opções: `:hits` e `:review`."
  def verdict(result, version, opts \\ []) do
    %Verdict{
      result: result,
      hits: Keyword.get(opts, :hits, []),
      review: Keyword.get(opts, :review, []),
      pack_version: version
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
  Os atributos de uma gravação em que as duas transcrições dão `result`. `overrides` passa por cima:
  `proof_result: :certo` faz as transcrições divergirem.
  """
  def attempt_attrs(item_id, result, version, overrides \\ []) do
    overrides = Map.new(overrides)
    {proof_result, overrides} = Map.pop(overrides, :proof_result, result)

    Map.merge(
      %{
        item_id: item_id,
        verdict: verdict(result, version),
        proof_verdict: verdict(proof_result, version),
        transcripts: %Transcripts{display: "I need to sleep.", proof: "I need to sleep."},
        speech_origin: :fake,
        speech_model: "fake"
      },
      overrides
    )
  end
end
