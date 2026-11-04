defmodule FluencyLab.SpeechTest do
  # A fachada troca a implementação na configuração, que é global.
  use ExUnit.Case, async: false

  import Mox

  alias FluencyLab.Speech
  alias FluencyLab.Speech.{Fake, HTTP, NotConfigured, Status, Transcript, Transcription}
  alias FluencyLab.SpeechContract

  setup :verify_on_exit!

  @config Path.expand("../../config/config.exs", __DIR__)
  @dockerfile Path.expand("../../../Dockerfile", __DIR__)

  defp texts(%Transcription{display: display, proof: proof}), do: {display.text, proof.text}

  describe "o que a instalação aceita" do
    test "o falso aceita texto digitado, o cliente HTTP aceita áudio, e a release nada" do
      assert Fake.input_mode() == :typed
      assert HTTP.input_mode() == :audio
      assert NotConfigured.input_mode() == :none
    end

    test "a configuração dos testes usa o falso, e Speech.input_mode/0 pergunta à implementação" do
      assert Speech.input_mode() == :typed
    end
  end

  describe "a transcrição falsa" do
    test "o texto digitado vira as duas transcrições, sem palavras nem tempos" do
      assert {:ok, %Transcription{origin: :fake, display: display, proof: proof} = transcription} =
               Fake.transcribe({:typed, "She works."})

      assert %Transcript{model: "fake", text: "She works.", words: nil, time_step_ms: nil} =
               display

      assert proof == display

      assert %{audio: nil, speech_code_sha256: nil, config_sha256: nil, timing_ms: nil} =
               transcription
    end

    test "duas versões separadas por | simulam a divergência (docs/08)" do
      assert {:ok, transcription} = Fake.transcribe({:typed, "She works. | She work."})
      assert texts(transcription) == {"She works.", "She work."}

      assert {:ok, transcription} = Fake.transcribe({:typed, "a|b|c"})
      assert texts(transcription) == {"a", "b|c"}

      assert {:ok, transcription} = Fake.transcribe({:typed, "|b"})
      assert texts(transcription) == {"", "b"}
    end

    test "texto vazio é válido: é o silêncio" do
      assert {:ok, transcription} = Fake.transcribe({:typed, ""})
      assert texts(transcription) == {"", ""}
    end

    test "o que não é texto é recusado, sem repetir a entrada no erro" do
      assert {:error, :invalid_input} = Fake.transcribe({:typed, <<0xFF>>})
      assert {:error, :invalid_input} = Fake.transcribe({:typed, 123})
      assert {:error, :invalid_input} = Fake.transcribe("sem o formato")
      assert {:error, :invalid_input} = Fake.transcribe({:audio, SpeechContract.audio!()})
    end

    test "é a implementação em uso nos testes" do
      assert {:ok, %Transcription{display: %Transcript{model: "fake"}}} =
               Speech.transcribe({:typed, "a"})
    end

    test "a saúde do falso é sempre boa, com a origem falsa" do
      assert {:ok, %Status{status: :ok, origin: :fake, problems: []}} = Speech.health()
    end
  end

  describe "sem Speech real, na release" do
    test "toda chamada dá erro, e o erro não repete a entrada" do
      assert {:error, :not_configured} = NotConfigured.transcribe({:typed, "xqzfala"})

      assert {:error, :not_configured} =
               NotConfigured.transcribe({:audio, SpeechContract.audio!()})

      assert {:error, :not_configured} = NotConfigured.health()
    end

    test "cada ambiente recebe a sua implementação, e o cliente HTTP ainda não entra (fatia 2a)" do
      impl = fn env ->
        Config.Reader.read!(@config, env: env)[:fluency_lab][Speech][:impl]
      end

      assert impl.(:prod) == NotConfigured
      assert impl.(:dev) == Fake
      assert impl.(:test) == Fake
    end

    test "o falso fica fora do que a release compila e da imagem" do
      refute File.exists?(Path.expand("../../lib/fluency_lab/speech/fake.ex", __DIR__))
      assert File.exists?(Path.expand("../../lib_dev/fluency_lab/speech/fake.ex", __DIR__))
      refute File.read!(@dockerfile) =~ "lib_dev"
    end
  end

  describe "a transcrição falsa liberada" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, :allow_fake_speech)
      on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, previous) end)
    end

    test "só com true; a release não tem o valor" do
      assert Speech.fake_allowed?()

      Application.put_env(:fluency_lab, :allow_fake_speech, "true")
      refute Speech.fake_allowed?()

      Application.delete_env(:fluency_lab, :allow_fake_speech)
      refute Speech.fake_allowed?()
    end
  end

  describe "a fachada, com o Mox" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Speech)
      Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
    end

    test "passa cada exemplo do contrato pela implementação configurada" do
      for example <- SpeechContract.examples() do
        expected = SpeechContract.expected(example)

        case example["path"] do
          "/v1/transcribe" ->
            audio = SpeechContract.audio(example)
            expect(Speech.Mock, :transcribe, fn {:audio, ^audio} -> expected end)
            assert Speech.transcribe({:audio, audio}) == expected

          "/v1/health" ->
            expect(Speech.Mock, :health, fn -> expected end)
            assert Speech.health() == expected
        end
      end
    end

    test "o modo de entrada também vem da implementação" do
      expect(Speech.Mock, :input_mode, fn -> :audio end)
      assert Speech.input_mode() == :audio
    end
  end

  test "a transcrição não aparece num inspect" do
    {:ok, transcription} = Fake.transcribe({:typed, "xqzfalaum|xqzfaladois"})
    inspected = inspect(transcription, limit: :infinity, printable_limit: :infinity)

    assert inspected =~ "fake"
    refute inspected =~ "xqzfalaum"
    refute inspected =~ "xqzfaladois"
  end
end
