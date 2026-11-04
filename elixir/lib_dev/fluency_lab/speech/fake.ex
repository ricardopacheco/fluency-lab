defmodule FluencyLab.Speech.Fake do
  @moduledoc """
  A transcrição falsa (docs/08, "Serviços externos atrás de interfaces"): o texto digitado vira as duas
  transcrições, e duas versões separadas por `|` simulam a divergência do ouvinte exigente. O texto digitado
  não tem palavras nem tempos, então `words` e `time_step_ms` ficam `nil`, e o que só o serviço daria
  (áudio, hashes e tempos das etapas) também.

  Fica em `lib_dev/`, fora do que a release compila (`elixirc_paths`, em `mix.exs`), porque as tentativas
  digitadas só existem no desenvolvimento e nos testes (docs/07, item 61).
  """

  @behaviour FluencyLab.Speech

  alias FluencyLab.Speech.{Status, Transcript, Transcription}

  @model "fake"

  @impl true
  def transcribe({:typed, text}) when is_binary(text) do
    if String.valid?(text) do
      {display, proof} = versions(text)

      {:ok,
       %Transcription{
         origin: :fake,
         display: %Transcript{model: @model, text: String.trim(display)},
         proof: %Transcript{model: @model, text: String.trim(proof)}
       }}
    else
      {:error, :invalid_input}
    end
  end

  def transcribe(_input), do: {:error, :invalid_input}

  @impl true
  def input_mode, do: :typed

  @impl true
  def health do
    model = %{model: @model, time_step_ms: nil}

    {:ok,
     %Status{
       status: :ok,
       origin: :fake,
       config_sha256: nil,
       models: %{display: model, proof: model},
       speech_code_sha256: nil,
       limits: nil,
       problems: []
     }}
  end

  defp versions(text) do
    case String.split(text, "|", parts: 2) do
      [same] -> {same, same}
      [display, proof] -> {display, proof}
    end
  end
end
