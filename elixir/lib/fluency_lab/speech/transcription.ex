defmodule FluencyLab.Speech.Transcription do
  @moduledoc """
  O que `FluencyLab.Speech` devolve: `display`, a transcrição que aparece na tela, `proof`, a que confere
  se a primeira não "corrigiu" o usuário (docs/05), `model`, a identificação do modelo, e `origin`, que
  é `:fake` ou `:local`. Uma transcrição vazia é válida: é silêncio ou falha do microfone (docs/03).

  São a fala do usuário em texto, e por isso `display` e `proof` ficam fora do `inspect`.
  """

  @derive {Inspect, only: [:model, :origin]}
  @enforce_keys [:display, :proof, :model, :origin]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          display: String.t(),
          proof: String.t(),
          model: String.t(),
          origin: :fake | :local
        }
end
