defmodule FluencyLab.Speech.Fake do
  @moduledoc """
  A transcrição falsa (docs/08, "Serviços externos atrás de interfaces"): o texto digitado vira as duas
  transcrições, e duas versões separadas por `|` simulam a divergência do ouvinte exigente.

  Fica em `lib_dev/`, fora do que a release compila (`elixirc_paths`, em `mix.exs`), porque as tentativas
  digitadas só existem no desenvolvimento e nos testes (docs/07, item 61).
  """

  @behaviour FluencyLab.Speech

  alias FluencyLab.Speech.Transcription

  @impl true
  def transcribe({:typed, text}) when is_binary(text) do
    if String.valid?(text) do
      {display, proof} = versions(text)

      {:ok,
       %Transcription{
         display: String.trim(display),
         proof: String.trim(proof),
         model: "fake",
         origin: :fake
       }}
    else
      {:error, :invalid_input}
    end
  end

  def transcribe(_input), do: {:error, :invalid_input}

  @impl true
  def input_mode, do: :typed

  defp versions(text) do
    case String.split(text, "|", parts: 2) do
      [same] -> {same, same}
      [display, proof] -> {display, proof}
    end
  end
end
