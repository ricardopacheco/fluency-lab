defmodule FluencyLab.Speech do
  @moduledoc """
  A transcrição da fala (docs/08, "Contextos" e "Serviços externos atrás de interfaces"). Devolve as duas
  transcrições do mesmo envio, a de exibição e a de prova (docs/03, "Ouvinte exigente"), e quem as fez.

  A implementação vem da configuração:

    * `FluencyLab.Speech.Fake`, em `lib_dev/`, só em desenvolvimento e nos testes: transforma o texto
      digitado nas duas transcrições, e `a|b` simula a divergência (docs/08);
    * `FluencyLab.Speech.HTTP`, o cliente do serviço de transcrição, pelo contrato
      `data/contracts/speech/v1.json` (docs/07, item 62). Entra com `SPEECH_URL`, no desenvolvimento e na
      release (`config/runtime.exs`), e com ele o drill grava;
    * `FluencyLab.Speech.NotConfigured`, na release sem `SPEECH_URL`: toda chamada devolve
      `{:error, :not_configured}`, e o drill não julga.

  ## Erros de `transcribe/1`

    * `:not_configured`: esta instalação não tem transcrição;
    * `:invalid_input`: a entrada não é uma que esta implementação entende;
    * `{:unavailable, motivo}`: o serviço não respondeu (fora do ar ou estourou o tempo);
    * `{:not_ready, :loading | :unavailable}`: o serviço respondeu, mas o motor ainda carrega ou não
      carregou. `health/0` traz o motivo;
    * `{:invalid_audio, motivo}`: o serviço recusou o áudio, com um motivo de `values.invalid_audio` do
      contrato (`:not_flac`, `:sample_rate`, `:channels`, `:bits_per_sample`, `:unknown_length`,
      `:corrupt` ou `:md5_mismatch`);
    * `:audio_too_long`: passou do limite de duração do serviço;
    * `:body_too_large` e `:unsupported_media_type`: o pedido saiu errado. O cliente não os provoca;
    * `{:invalid_fake_transcript, motivo}`: só o serviço roteirizado, sem o cabeçalho do texto ou com ele
      torto;
    * `:transcription_failed`: o motor falhou;
    * `:fake_speech_refused`: o serviço é o falso (`origin: "fake"`), e esta instalação não aceita a
      transcrição falsa (`fake_allowed?/0`);
    * `:out_of_contract`: a resposta não segue o contrato, inclusive por trazer um valor desconhecido.

  ## A fala do usuário

  O áudio e a transcrição são a fala do usuário. `FluencyLab.Audio`, `Transcription`, `Transcript` e `Word`
  os escondem num `inspect`, e nenhum erro daqui os carrega: só átomos.

  ## O que a tela pode oferecer

  `input_mode/0` diz o que esta instalação aceita, para a tela não oferecer um campo que não funcionaria:
  `:typed` no falso, `:audio` no cliente HTTP e `:none` sem `Speech`. Quem responde é a implementação, e não
  o ambiente, então o teste e a release chegam à mesma resposta pelo mesmo caminho.
  """

  alias FluencyLab.Audio
  alias FluencyLab.Speech.{Status, Transcription}

  @typedoc "O que foi enviado: o texto digitado, só no falso, ou a gravação."
  @type input :: {:typed, String.t()} | {:audio, Audio.t()}

  @type unavailable :: {:unavailable, reason :: term()}

  @type error ::
          :not_configured
          | :invalid_input
          | unavailable()
          | {:not_ready, :loading | :unavailable}
          | {:invalid_audio, atom()}
          | :audio_too_long
          | :body_too_large
          | :unsupported_media_type
          | {:invalid_fake_transcript, atom()}
          | :transcription_failed
          | :fake_speech_refused
          | :out_of_contract

  @type health_error ::
          :not_configured
          | unavailable()
          | {:not_ready, Status.t()}
          | :fake_speech_refused
          | :out_of_contract

  @typedoc "O que esta instalação aceita."
  @type input_mode :: :typed | :audio | :none

  @callback transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}
  @callback input_mode() :: input_mode()
  @callback health() :: {:ok, Status.t()} | {:error, health_error()}

  @doc "As duas transcrições do que foi enviado."
  @spec transcribe(input()) :: {:ok, Transcription.t()} | {:error, error()}
  def transcribe(input), do: impl().transcribe(input)

  @doc "O que esta instalação aceita: `:typed`, `:audio` ou `:none`."
  @spec input_mode() :: input_mode()
  def input_mode, do: impl().input_mode()

  @doc """
  A saúde do serviço, para o aviso antes de gravar. Com o motor carregando ou sem carregar,
  `{:error, {:not_ready, status}}`, com o estado e os `problems`.
  """
  @spec health() :: {:ok, Status.t()} | {:error, health_error()}
  def health, do: impl().health()

  @doc """
  Se esta instalação aceita a transcrição falsa: só com `allow_fake_speech: true`, que existe só em
  `config/dev.exs` e `config/test.exs` (docs/07, item 61), e a release não lê esses arquivos. Qualquer
  outro valor recusa. Valem por ela o cliente HTTP, que recusa o serviço falso, e o `Attempts`, que recusa
  a tentativa digitada.
  """
  @spec fake_allowed?() :: boolean()
  def fake_allowed?, do: Application.get_env(:fluency_lab, :allow_fake_speech) == true

  defp impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]
end
