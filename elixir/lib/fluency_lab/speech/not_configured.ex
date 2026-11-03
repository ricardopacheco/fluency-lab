defmodule FluencyLab.Speech.NotConfigured do
  @moduledoc """
  A implementação da release, enquanto o `Speech` real não existe: nada é transcrito, e o drill não julga.
  Quem chama `FluencyLab.Drills.submit/3` recebe `{:error, {:speech, :not_configured}}`.
  """

  @behaviour FluencyLab.Speech

  @impl true
  def transcribe(_input), do: {:error, :not_configured}

  @impl true
  def input_mode, do: :none
end
