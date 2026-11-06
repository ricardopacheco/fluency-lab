defmodule FluencyLab.Judge.RuntimeConfigTest do
  # Mexe no ambiente do sistema, que é global.
  use ExUnit.Case, async: false

  @runtime Path.expand("../../../config/runtime.exs", __DIR__)

  setup do
    previous = System.get_env("JUDGE_URL")

    on_exit(fn ->
      if previous, do: System.put_env("JUDGE_URL", previous), else: System.delete_env("JUDGE_URL")
    end)
  end

  test "sem JUDGE_URL, a porta que o docker-compose.yml publica nesta máquina" do
    System.delete_env("JUDGE_URL")

    assert base_url() == "http://127.0.0.1:5001"
  end

  test "com JUDGE_URL, o valor dele" do
    System.put_env("JUDGE_URL", "http://judge:5001")

    assert base_url() == "http://judge:5001"
  end

  defp base_url do
    config = Config.Reader.read!(@runtime, env: :test)

    config[:fluency_lab][FluencyLab.Judge.HTTP][:base_url]
  end
end
