defmodule FluencyLab.Attempts.Transcripts do
  @moduledoc """
  As duas transcrições de uma gravação: `display`, a que aparece na tela, e `proof`, a que confere se a
  primeira não "corrigiu" o usuário (docs/05). A transcrição vazia é válida: é silêncio ou falha do
  microfone (docs/03, "Comparação das respostas").

  São a fala do usuário em texto. Por isso nada delas aparece num `inspect`, inclusive num relatório
  de crash ou num *assign* do LiveView.
  """

  @derive {Inspect, only: []}
  @enforce_keys [:display, :proof]
  defstruct @enforce_keys

  @type t :: %__MODULE__{display: String.t(), proof: String.t()}
end
