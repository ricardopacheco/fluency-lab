defmodule FluencyLab.Attempts.Attempt do
  @moduledoc """
  Uma gravação enviada e tudo o que ela grava (docs/03, "Estatísticas"). Nunca muda depois de gravada.

  `hits` e `proof_hits` são os achados das regras fixas em cada transcrição, em JSON, como em
  `FluencyLab.Judge.Hit`. `review` junta os motivos das duas para ir à revisão diária, e a marca interna
  fica em `not_counted_reason`.

  A voz (docs/07, item 62):

    * `display_model` e `proof_model`: os dois modelos de transcrição (`FluencyLab.Attempts.SpeechModel`);
    * `display_words` e `proof_words`: as palavras de cada transcrição, com os tempos
      (`FluencyLab.Attempts.Words`). `nil` no texto digitado;
    * `audio_sha256`, `audio_samples_sha256` e `audio_duration_ms`: a gravação, cujo FLAC fica no S3 local
      (`FluencyLab.Recordings`). `nil` no texto digitado.

  As transcrições, as palavras e os achados, cujo `span` é o que foi falado, ficam fora do `inspect` e dos
  changesets inspecionados.
  """
  use Ecto.Schema

  alias FluencyLab.Attempts.{SpeechModel, Words}
  alias FluencyLab.Content.{Item, ItemVersion, Load}
  alias FluencyLab.Judge.Verdict
  alias FluencyLab.Settings.Version

  @judged [:certo, :errado, :nao_reconhecido]

  schema "attempts" do
    field :practiced_on, :date
    field :attempted_at, :utc_datetime_usec

    belongs_to :item, Item, type: :string
    belongs_to :item_version, ItemVersion
    belongs_to :content_load, Load
    belongs_to :settings_version, Version

    field :drill_type, Ecto.Enum, values: [:cue_pt, :transform, :frame, :chunk]
    field :speech_origin, Ecto.Enum, values: [:fake, :local]
    belongs_to :display_model, SpeechModel
    belongs_to :proof_model, SpeechModel

    field :kind, Ecto.Enum, values: [:drill, :training_repeat, :end_of_day]
    field :display_result, Ecto.Enum, values: @judged
    field :proof_result, Ecto.Enum, values: @judged
    field :result, Ecto.Enum, values: @judged ++ [:divergente, :nao_entendido]

    field :hits, {:array, :map}, redact: true
    field :proof_hits, {:array, :map}, redact: true

    # Sem CHECK no banco: a lista vem de um lugar só, e o Ecto.Enum recusa o resto ao gravar e ao ler.
    field :review, {:array, Ecto.Enum}, values: Verdict.review_reasons()

    field :self_corrected, :boolean
    field :counted, :boolean

    field :not_counted_reason, Ecto.Enum,
      values: [
        :not_recognized,
        :repeat_request,
        :not_understood,
        :internal_mark,
        :training_repeat,
        :end_of_day
      ]

    field :points, :integer
    field :tries_to_correct, :integer

    field :display_transcript, :string, redact: true
    field :proof_transcript, :string, redact: true

    field :display_words, Words, redact: true
    field :proof_words, Words, redact: true

    field :audio_sha256, :string
    field :audio_samples_sha256, :string
    field :audio_duration_ms, :integer
  end

  @type t :: %__MODULE__{}
end
