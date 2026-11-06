defmodule FluencyLab.Attempts.SpeechModel do
  @moduledoc """
  Um modelo de transcrição como ele rodou: a "versão do modelo de transcrição" que cada tentativa grava
  (docs/03, "Estatísticas"; docs/07, item 62). A tentativa aponta dois, o de exibição e o de prova, que
  podem ser a mesma linha.

  A identidade é tudo o que muda o que o modelo transcreve: `origin`, `name`, `time_step_ms`,
  `config_sha256` e `speech_code_sha256` (`data/contracts/speech/v1.json`). O texto digitado do
  `Speech.Fake` não tem resolução nem hashes, e esses campos ficam `nil`. A linha nasce na transação da
  primeira tentativa que a usa e nunca muda nem some: gatilhos recusam `UPDATE`, `DELETE` e `REPLACE`.

  O nome vem do serviço como texto livre, e um serviço com defeito poderia pôr a fala nele (veja
  `FluencyLab.Speech.Transcript`). Por isso ele fica fora do `inspect`.
  """
  use Ecto.Schema

  @identity [:origin, :name, :time_step_ms, :config_sha256, :speech_code_sha256]

  schema "speech_models" do
    field :origin, Ecto.Enum, values: [:fake, :local]
    field :name, :string, redact: true
    field :time_step_ms, :integer
    field :config_sha256, :string
    field :speech_code_sha256, :string
  end

  @type t :: %__MODULE__{}

  @doc "Os campos que, juntos, identificam um modelo."
  @spec identity() :: [atom()]
  def identity, do: @identity
end
