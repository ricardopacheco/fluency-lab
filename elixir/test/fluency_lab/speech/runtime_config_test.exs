defmodule FluencyLab.Speech.RuntimeConfigTest do
  # Mexe no ambiente do sistema, que é global.
  use ExUnit.Case, async: false

  @runtime Path.expand("../../../config/runtime.exs", __DIR__)

  setup do
    previous = System.get_env("SPEECH_URL")

    on_exit(fn ->
      if previous,
        do: System.put_env("SPEECH_URL", previous),
        else: System.delete_env("SPEECH_URL")
    end)
  end

  test "sem SPEECH_URL, a porta do serviço roteirizado nesta máquina" do
    System.delete_env("SPEECH_URL")

    assert base_url() == "http://127.0.0.1:5002"
  end

  test "com SPEECH_URL, o valor dele" do
    System.put_env("SPEECH_URL", "http://speech:5002")

    assert base_url() == "http://speech:5002"
  end

  defp base_url do
    config = Config.Reader.read!(@runtime, env: :test)

    config[:fluency_lab][FluencyLab.Speech.HTTP][:base_url]
  end
end
