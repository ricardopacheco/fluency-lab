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

  ## O que a tela pode oferecer

  `input_mode/0` diz o que esta instalação aceita, para a tela não oferecer um campo que não funcionaria:
  `:typed` só no falso, e `:none` enquanto não houver `Speech` real. Quem responde é a implementação, e não
  o ambiente, então o teste e a release chegam à mesma resposta pelo mesmo caminho.
  """

  alias FluencyLab.Speech.Transcription

  @typedoc "O que foi enviado. O áudio entra aqui com o `Speech` real."
  @type input :: {:typed, String.t()}

  @type error :: :not_configured | :invalid_input | {:unavailable, reason :: term()}

  @typedoc "O que esta instalação aceita. O áudio entra aqui com o `Speech` real."
  @type input_mode :: :typed | :none

  @callback transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}
  @callback input_mode() :: input_mode()

  @doc "As duas transcrições do que foi enviado."
  @spec transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}
  def transcribe(input), do: impl().transcribe(input)

  @doc "O que esta instalação aceita: `:typed` ou `:none`."
  @spec input_mode() :: input_mode()
  def input_mode, do: impl().input_mode()

  defp impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]
end
