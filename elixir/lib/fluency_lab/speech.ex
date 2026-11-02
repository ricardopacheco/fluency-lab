defmodule FluencyLab.Speech do
  @moduledoc """
  A transcrição da fala (docs/08, "Contextos" e "Serviços externos atrás de interfaces"). Devolve as duas
  transcrições do mesmo envio, a de exibição e a de prova (docs/03, "Ouvinte exigente"), e quem as fez.

  A implementação vem da configuração:

    * `FluencyLab.Speech.Fake`, em `lib_dev/`, só em desenvolvimento e nos testes: transforma o texto
      digitado nas duas transcrições, e `a|b` simula a divergência (docs/08);
    * `FluencyLab.Speech.NotConfigured`, na release: não existe `Speech` real nesta entrega, então toda
      chamada devolve `{:error, :not_configured}`, e o drill não julga.

  ## Erros de `transcribe/1`

    * `:not_configured`: esta instalação não tem transcrição;
    * `:invalid_input`: a entrada não é uma que esta implementação entende;
    * `{:unavailable, motivo}`: reservado para o serviço real, fora do ar ou sem responder.

  ## A fala do usuário

  A transcrição é a fala em texto. `FluencyLab.Speech.Transcription` a esconde num `inspect`, e nenhum
  erro daqui a carrega.
  """

  alias FluencyLab.Speech.Transcription

  @typedoc "O que foi enviado. O áudio entra aqui com o `Speech` real."
  @type input :: {:typed, String.t()}

  @type error :: :not_configured | :invalid_input | {:unavailable, reason :: term()}

  @callback transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}

  @doc "As duas transcrições do que foi enviado."
  @spec transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}
  def transcribe(input), do: impl().transcribe(input)

  defp impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]
end
