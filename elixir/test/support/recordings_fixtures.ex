defmodule FluencyLab.RecordingsFixtures do
  @moduledoc """
  As gravações nos testes. O áudio é sintético, das fixtures do contrato (`data/contracts/speech/fixtures/`):
  nunca voz.
  """

  alias FluencyLab.Audio
  alias FluencyLab.SpeechContract

  @doc """
  Um `%Audio{}` de 1,5 s de silêncio. `marker` vai no fim dos bytes, para cada gravação ter o seu hash, e
  serve aos testes de privacidade: ele não pode aparecer em lugar nenhum além do S3.
  """
  def audio(marker \\ "") do
    {:ok, audio} = Audio.from_flac(SpeechContract.fixture("silence-1500ms.flac") <> marker)
    audio
  end

  @doc "O sha256 dos bytes, como o `Audio` o calcula."
  def sha256_of(%Audio{flac: flac}), do: sha256_of(flac)
  def sha256_of(bytes), do: :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower)
end
