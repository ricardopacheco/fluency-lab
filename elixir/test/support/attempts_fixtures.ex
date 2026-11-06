defmodule FluencyLab.AttemptsFixtures do
  @moduledoc """
  O que `FluencyLab.Attempts.record_attempt/2` recebe. Os vereditos são escritos à mão, como os que
  `FluencyLab.Judge` devolve: nesta camada, o serviço não entra.

  Onde se pede um pacote, vale o mapa `%{version, content_sha256}` ou só a versão. Só com a versão, o
  `content_sha256` é inventado: serve à sessão sem banco e aos casos de outro pacote. Para gravar, use
  `loaded_pack/0`, o pacote que está no banco.
  """

  alias FluencyLab.Content
  alias FluencyLab.Content.Load
  alias FluencyLab.Judge.{Hit, Verdict}
  alias FluencyLab.Audio
  alias FluencyLab.Speech.{Transcript, Transcription, Word}

  @invented_sha256 String.duplicate("f", 64)

  @doc """
  O texto digitado, como o `Speech.Fake` o devolve: sem palavras, tempos, áudio nem hashes. Opções:
  `:models`, `{exibição, prova}`, e `:origin`.
  """
  def typed(display, proof \\ nil, opts \\ []) do
    {display_model, proof_model} = Keyword.get(opts, :models, {"fake", "fake"})

    %Transcription{
      origin: Keyword.get(opts, :origin, :fake),
      display: %Transcript{model: display_model, text: display},
      proof: %Transcript{model: proof_model, text: proof || display}
    }
  end

  @doc """
  Uma transcrição do serviço, com as palavras do texto dividindo a duração em partes iguais, como o motor
  roteirizado. Opções: `:origin` (`:local`), `:duration_ms` (1500), `:models`, `:time_step_ms` (10),
  `:config_sha256`, `:speech_code_sha256` e `:samples_sha256`.
  """
  def voiced(display, proof \\ nil, opts \\ []) do
    duration = Keyword.get(opts, :duration_ms, 1500)
    step = Keyword.get(opts, :time_step_ms, 10)
    {display_model, proof_model} = Keyword.get(opts, :models, {"tdt", "ctc"})

    %Transcription{
      origin: Keyword.get(opts, :origin, :local),
      display: voiced_transcript(display_model, display, duration, step),
      proof: voiced_transcript(proof_model, proof || display, duration, step),
      audio: %{
        duration_ms: duration,
        samples_sha256: Keyword.get(opts, :samples_sha256, String.duplicate("a", 64))
      },
      speech_code_sha256: Keyword.get(opts, :speech_code_sha256, String.duplicate("c", 64)),
      config_sha256: Keyword.get(opts, :config_sha256, String.duplicate("d", 64)),
      timing_ms: %{decode: 1, queue: 0, display: 10, proof: 10, total: 21}
    }
  end

  defp voiced_transcript(model, text, duration, step) do
    words = String.split(text, " ", trim: true)
    share = if words == [], do: 0, else: div(duration, length(words))

    %Transcript{
      model: model,
      text: Enum.join(words, " "),
      time_step_ms: step,
      words:
        words
        |> Enum.with_index()
        |> Enum.map(fn {word, i} ->
          %Word{word: word, start_ms: i * share, end_ms: (i + 1) * share}
        end)
    }
  end

  @doc """
  Uma gravação sem FLAC, para gravar a tentativa sem passar pelo S3: o `Attempts` só lê o hash e a duração.
  """
  def recording(duration_ms \\ 1500, sha256 \\ String.duplicate("b", 64)) do
    %Audio{flac: "", sha256: sha256, duration_ms: duration_ms}
  end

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
  `overrides` passa por cima: `proof_result: :certo` faz as transcrições divergirem, e
  `speech_origin: :local` troca o texto digitado por uma transcrição do serviço, com a gravação.
  """
  def attempt_attrs(item_id, result, pack, overrides \\ []) do
    overrides = Map.new(overrides)
    {proof_result, overrides} = Map.pop(overrides, :proof_result, result)
    {origin, overrides} = Map.pop(overrides, :speech_origin, :fake)

    speech =
      case origin do
        :local -> %{transcription: voiced("I need to sleep."), recording: recording()}
        _typed -> %{transcription: typed("I need to sleep.", nil, origin: origin)}
      end

    %{
      item_id: item_id,
      verdict: verdict(result, pack),
      proof_verdict: verdict(proof_result, pack)
    }
    |> Map.merge(speech)
    |> Map.merge(overrides)
  end
end
