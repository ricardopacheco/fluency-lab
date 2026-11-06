defmodule FluencyLabWeb.VoiceModeConfigTest do
  @moduledoc """
  A voz entra quando a transcrição está configurada, com `SPEECH_URL` (docs/07, item 62): o `Speech` de cada
  ambiente e, no desenvolvimento, o banco à parte. A tela pergunta o modo a `Drills.input_mode/0`, que sai
  daqui. Com a voz entra também o S3 local das gravações, com o endereço e as credenciais só de
  `S3_URL`, `S3_ACCESS_KEY_ID` e `S3_SECRET_ACCESS_KEY` (docs/08, "A voz na tentativa").
  """
  # Mexe no ambiente do sistema, que é global.
  use ExUnit.Case, async: false

  alias FluencyLab.Speech
  alias FluencyLab.Storage

  @config Path.expand("../../config/config.exs", __DIR__)
  @runtime Path.expand("../../config/runtime.exs", __DIR__)

  # O que uma leitura de runtime.exs em :prod pede, para o teste chegar até o que interessa.
  @prod_env %{
    "DATABASE_PATH" => "/storage/x.db",
    "SECRET_KEY_BASE" => "segredo",
    "APP_TIMEZONE" => "America/Sao_Paulo"
  }

  @s3_env %{
    "S3_URL" => "http://s3:7070",
    "S3_ACCESS_KEY_ID" => "chave",
    "S3_SECRET_ACCESS_KEY" => "segredo-do-s3"
  }

  setup do
    names = ["SPEECH_URL" | Map.keys(@prod_env) ++ Map.keys(@s3_env)]
    previous = Map.new(names, &{&1, System.get_env(&1)})
    Enum.each(names, &System.delete_env/1)

    on_exit(fn ->
      for {name, value} <- previous do
        if value, do: System.put_env(name, value), else: System.delete_env(name)
      end
    end)
  end

  # Como na subida: config.exs, com o arquivo do ambiente, e o runtime.exs por cima.
  defp config(env) do
    if env == :prod, do: System.put_env(@prod_env)

    Config.Reader.merge(
      Config.Reader.read!(@config, env: env),
      Config.Reader.read!(@runtime, env: env)
    )
  end

  defp speech(env), do: config(env)[:fluency_lab][Speech][:impl]

  defp storage(env), do: config(env)[:fluency_lab][Storage][:impl]
  defp s3(env), do: config(env)[:fluency_lab][Storage.S3]

  defp dev_database, do: config(:dev)[:fluency_lab][FluencyLab.Repo][:database]

  test "sem SPEECH_URL, cada ambiente fica com o seu: digitado, falso nos testes e nada na release" do
    assert speech(:dev) == Speech.Fake
    assert speech(:test) == Speech.Fake
    assert speech(:prod) == Speech.NotConfigured
  end

  test "com SPEECH_URL, o desenvolvimento e a release gravam" do
    System.put_env("SPEECH_URL", "http://127.0.0.1:8002")
    System.put_env(@s3_env)

    assert speech(:dev) == Speech.HTTP
    assert speech(:prod) == Speech.HTTP
  end

  describe "o S3 das gravações" do
    test "sem SPEECH_URL, não é exigido, e nada sai" do
      System.put_env(@s3_env)

      assert storage(:dev) == Storage.NotConfigured
      assert storage(:prod) == Storage.NotConfigured
      assert s3(:dev) == nil
      assert s3(:prod) == nil
    end

    test "com a voz, o endereço e as credenciais vêm só das três variáveis" do
      System.put_env("SPEECH_URL", "http://speech:8000")
      System.put_env(@s3_env)

      for env <- [:dev, :prod] do
        assert storage(env) == Storage.S3

        assert s3(env) == [
                 url: "http://s3:7070",
                 access_key_id: "chave",
                 secret_access_key: "segredo-do-s3"
               ]
      end
    end

    test "com a voz, faltando uma das três, a subida falha, no desenvolvimento e na release" do
      System.put_env("SPEECH_URL", "http://speech:8000")

      for env <- [:dev, :prod], missing <- Map.keys(@s3_env), value <- [nil, ""] do
        System.put_env(@s3_env)
        if value, do: System.put_env(missing, value), else: System.delete_env(missing)

        assert_raise RuntimeError,
                     ~r/S3_URL, S3_ACCESS_KEY_ID and S3_SECRET_ACCESS_KEY are required/,
                     fn ->
                       config(env)
                     end
      end
    end

    test "nos testes, o Mox, e o cliente aponta só o VersityGW de testes, sem ler as variáveis" do
      System.put_env("SPEECH_URL", "http://127.0.0.1:8002")
      System.put_env(@s3_env)

      assert storage(:test) == Storage.Mock
      assert s3(:test)[:url] == "http://127.0.0.1:8004"
      assert s3(:test)[:access_key_id] == "fluency-lab-test"
    end
  end

  test "nos testes, SPEECH_URL só aponta o serviço dos testes de :integration" do
    System.put_env("SPEECH_URL", "http://127.0.0.1:8002")

    assert speech(:test) == Speech.Fake
  end

  test "SPEECH_URL vazia é como sem ela" do
    System.put_env("SPEECH_URL", "")

    assert speech(:dev) == Speech.Fake
    assert Path.basename(dev_database()) == "fluency_lab_dev.db"
  end

  test "no desenvolvimento, a voz usa outro banco, e DATABASE_PATH vence os dois" do
    assert Path.basename(dev_database()) == "fluency_lab_dev.db"

    System.put_env("SPEECH_URL", "http://127.0.0.1:8002")
    System.put_env(@s3_env)
    assert Path.basename(dev_database()) == "fluency_lab_dev_voice.db"

    System.put_env("DATABASE_PATH", "/tmp/outro.db")
    assert dev_database() == "/tmp/outro.db"
  end
end
