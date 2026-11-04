defmodule FluencyLab.Speech.NotConfigured do
  @moduledoc """
  A implementação da release, enquanto o `Speech` real não entra (fatia 2a; docs/07, item 62): nada é
  transcrito, e o drill não julga. Quem chama `FluencyLab.Drills.submit/3` recebe
  `{:error, {:speech, :not_configured}}`.
  """

  @behaviour FluencyLab.Speech

  @impl true
  def transcribe(_input), do: {:error, :not_configured}

  @impl true
  def input_mode, do: :none

  @impl true
  def health, do: {:error, :not_configured}
end
