defmodule FluencyLab.Content.RuntimeConfigTest do
  # Mexe no ambiente do sistema, que é global.
  use ExUnit.Case, async: false

  @runtime Path.expand("../../../config/runtime.exs", __DIR__)
  @compose Path.expand("../../../../docker-compose.yml", __DIR__)

  setup do
    previous = System.get_env("CONTENT_PACK")

    on_exit(fn ->
      if previous,
        do: System.put_env("CONTENT_PACK", previous),
        else: System.delete_env("CONTENT_PACK")
    end)
  end

  test "sem CONTENT_PACK, tmp/packs/current do repositório" do
    System.delete_env("CONTENT_PACK")

    assert pack_path() == Path.expand("../../../../tmp/packs/current", __DIR__)
  end

  test "com CONTENT_PACK, o valor dela" do
    System.put_env("CONTENT_PACK", "/packs/current")

    assert pack_path() == "/packs/current"
  end

  test "no Docker, o app enxerga os pacotes sem poder escrever neles" do
    compose = File.read!(@compose)

    assert compose =~ "CONTENT_PACK: /packs/current"
    [app, _judge] = String.split(compose, "\n  judge:\n")
    assert app =~ "- ./tmp/packs:/packs:ro"
  end

  defp pack_path do
    config = Config.Reader.read!(@runtime, env: :test)

    config[:fluency_lab][FluencyLab.Content][:pack_path]
  end
end
