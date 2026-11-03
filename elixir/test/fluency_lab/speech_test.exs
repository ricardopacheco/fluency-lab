defmodule FluencyLab.SpeechTest do
  use ExUnit.Case, async: true

  alias FluencyLab.Speech
  alias FluencyLab.Speech.{Fake, NotConfigured, Transcription}

  @config Path.expand("../../config/config.exs", __DIR__)
  @dockerfile Path.expand("../../../Dockerfile", __DIR__)

  describe "o que a instalação aceita" do
    test "o falso aceita texto digitado, e a release não aceita nada (docs/07, item 61)" do
      assert Fake.input_mode() == :typed
      assert NotConfigured.input_mode() == :none
    end

    test "a configuração dos testes usa o falso, e Speech.input_mode/0 pergunta à implementação" do
      assert Speech.input_mode() == :typed
    end
  end

  describe "a transcrição falsa" do
    test "o texto digitado vira as duas transcrições" do
      assert {:ok, %Transcription{display: "She works.", proof: "She works.", model: "fake"}} =
               Fake.transcribe({:typed, "She works."})
    end

    test "duas versões separadas por | simulam a divergência (docs/08)" do
      assert {:ok, %Transcription{display: "She works.", proof: "She work.", origin: :fake}} =
               Fake.transcribe({:typed, "She works. | She work."})

      assert {:ok, %Transcription{display: "a", proof: "b|c"}} =
               Fake.transcribe({:typed, "a|b|c"})

      assert {:ok, %Transcription{display: "", proof: "b"}} = Fake.transcribe({:typed, "|b"})
    end

    test "texto vazio é válido: é o silêncio" do
      assert {:ok, %Transcription{display: "", proof: ""}} = Fake.transcribe({:typed, ""})
    end

    test "o que não é texto é recusado, sem repetir a entrada no erro" do
      assert {:error, :invalid_input} = Fake.transcribe({:typed, <<0xFF>>})
      assert {:error, :invalid_input} = Fake.transcribe({:typed, 123})
      assert {:error, :invalid_input} = Fake.transcribe("sem o formato")
    end

    test "é a implementação em uso nos testes" do
      assert {:ok, %Transcription{model: "fake"}} = Speech.transcribe({:typed, "a"})
    end
  end

  describe "sem Speech real, na release" do
    test "toda chamada dá erro, e o erro não repete a entrada" do
      assert {:error, :not_configured} = NotConfigured.transcribe({:typed, "xqzfala"})
    end

    test "cada ambiente recebe a sua implementação" do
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

  test "a transcrição não aparece num inspect" do
    {:ok, transcription} = Fake.transcribe({:typed, "xqzfalaum|xqzfaladois"})
    inspected = inspect(transcription, limit: :infinity, printable_limit: :infinity)

    assert inspected =~ "fake"
    refute inspected =~ "xqzfalaum"
    refute inspected =~ "xqzfaladois"
  end
end
