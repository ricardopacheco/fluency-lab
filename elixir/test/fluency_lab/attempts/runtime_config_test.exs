defmodule FluencyLab.Attempts.RuntimeConfigTest do
  @moduledoc "O que cada ambiente recebe. O valor em vigor na conexão é conferido em `FluencyLab.SchemaTest`."
  # Mexe no ambiente do sistema, que é global.
  use ExUnit.Case, async: false

  alias FluencyLab.Attempts.Clock

  @config Path.expand("../../../config/config.exs", __DIR__)
  @runtime Path.expand("../../../config/runtime.exs", __DIR__)
  @root Path.expand("../../../..", __DIR__)

  # O que uma leitura de runtime.exs em :prod pede, para o teste chegar até o que interessa.
  @prod_env %{"DATABASE_PATH" => "/storage/x.db", "SECRET_KEY_BASE" => "segredo"}

  setup do
    names = ["APP_TIMEZONE" | Map.keys(@prod_env)]
    previous = Map.new(names, &{&1, System.get_env(&1)})
    System.delete_env("APP_TIMEZONE")

    on_exit(fn ->
      for {name, value} <- previous do
        if value, do: System.put_env(name, value), else: System.delete_env(name)
      end
    end)
  end

  defp timezone(env) do
    Config.Reader.read!(@runtime, env: env)[:fluency_lab][Clock][:timezone]
  end

  describe "APP_TIMEZONE" do
    test "em desenvolvimento e nos testes, o padrão é o do usuário" do
      assert timezone(:dev) == "America/Sao_Paulo"
      assert timezone(:test) == "America/Sao_Paulo"
    end

    test "o valor da variável vence" do
      System.put_env("APP_TIMEZONE", "Asia/Tokyo")

      assert timezone(:dev) == "Asia/Tokyo"
    end

    test "na release, a variável é obrigatória" do
      System.put_env(@prod_env)

      assert_raise RuntimeError, ~r/APP_TIMEZONE is missing/, fn -> timezone(:prod) end

      System.put_env("APP_TIMEZONE", "America/Sao_Paulo")
      assert timezone(:prod) == "America/Sao_Paulo"
    end

    test "o compose e o modelo do .env trazem o fuso do usuário" do
      assert File.read!(Path.join(@root, "docker-compose.yml")) =~
               "APP_TIMEZONE: ${APP_TIMEZONE:-America/Sao_Paulo}"

      assert File.read!(Path.join(@root, ".env.example")) =~ "\nAPP_TIMEZONE=America/Sao_Paulo\n"
    end
  end

  describe "cada ambiente" do
    test "o banco grava com synchronous full em dev e na release" do
      for env <- [:dev, :prod, :test] do
        config = Config.Reader.read!(@config, env: env)

        assert config[:fluency_lab][FluencyLab.Repo][:synchronous] == :full, "#{env}"
      end
    end

    test "o runtime.exs não troca o synchronous nem libera a origem falsa" do
      System.put_env(@prod_env)
      System.put_env("APP_TIMEZONE", "America/Sao_Paulo")

      config = Config.Reader.read!(@runtime, env: :prod)[:fluency_lab]

      refute Keyword.has_key?(config[FluencyLab.Repo], :synchronous)
      refute Keyword.has_key?(config, FluencyLab.Attempts)
    end

    test "a release não libera a origem falsa; só o desenvolvimento e os testes" do
      allowed = fn env ->
        Config.Reader.read!(@config, env: env)[:fluency_lab][FluencyLab.Attempts][
          :allow_fake_speech
        ]
      end

      assert allowed.(:prod) == nil
      assert allowed.(:dev) == true
      assert allowed.(:test) == true
    end

    test "o banco de fusos não se atualiza pela rede, em nenhum ambiente" do
      for env <- [:dev, :prod, :test] do
        assert Config.Reader.read!(@config, env: env)[:tzdata][:autoupdate] == :disabled
      end

      assert Application.fetch_env!(:tzdata, :autoupdate) == :disabled
    end
  end
end
