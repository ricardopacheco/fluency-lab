defmodule FluencyLab.Content.CommandTest do
  @moduledoc "Regra 8 da carga: o comando compara as versões, avisa e não desfaz nem recarrega nada."
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureIO
  import FluencyLab.ContentFixtures
  import Mox

  alias FluencyLab.Content
  alias FluencyLab.Content.Command
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Status

  setup :verify_on_exit!

  setup do
    %{dir: write_pack(packs_root(), "2026.01.01-1")}
  end

  # O Judge com o pacote da pasta `dir`, ou com outra `version` e o conteúdo dela.
  defp status(dir, version \\ nil) do
    manifest = read_manifest(dir)

    %Status{
      status: :ok,
      pack_version: version || manifest["version"],
      content_sha256: manifest["content_sha256"],
      judge_code_sha256: String.duplicate("c", 64),
      problems: []
    }
  end

  # Mox falha em qualquer chamada sem expectativa: nenhum destes testes aceita um reload/0.
  defp run_command(opts) do
    parent = self()

    stderr =
      capture_io(:stderr, fn ->
        stdout =
          capture_io(fn ->
            send(parent, {:outcome, Command.load_and_report(opts)})
          end)

        send(parent, {:stdout, stdout})
      end)

    assert_received {:outcome, outcome}
    assert_received {:stdout, stdout}
    %{outcome: outcome, stdout: stdout, stderr: stderr}
  end

  test "com o Judge no mesmo pacote, diz isso e não avisa nada", %{dir: dir} do
    expect(Judge.Mock, :health, fn -> {:ok, status(dir)} end)

    %{outcome: :ok, stdout: stdout, stderr: stderr} = run_command(path: dir)

    assert stdout =~
             "Pacote 2026.01.01-1 carregado (commit abcdef0): 4 itens, 2 regras, 2 fichas e 2 regras fixas."

    assert stdout =~ "Itens: 4 novos, 0 alterados, 0 aposentados, 0 reativados"
    assert stdout =~ "Judge: no mesmo pacote, 2026.01.01-1."
    assert stderr == ""
  end

  test "com o Judge noutra versão, avisa e a carga continua valendo", %{dir: dir} do
    expect(Judge.Mock, :health, fn -> {:ok, status(dir, "2025.12.31-1")} end)

    %{outcome: :ok, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "o Judge está na versão 2025.12.31-1, e o app carregou a 2026.01.01-1"
    assert stderr =~ "/v1/reload"
    assert Content.current_version() == "2026.01.01-1"
  end

  test "com o Judge na mesma versão e outro conteúdo, avisa com os dois content_sha256", %{
    dir: dir
  } do
    other = %{status(dir) | content_sha256: String.duplicate("1", 64)}
    expect(Judge.Mock, :health, fn -> {:ok, other} end)

    %{outcome: :ok, stdout: stdout, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "o Judge tem a versão 2026.01.01-1 com outro conteúdo"
    assert stderr =~ "content_sha256 111111111111"
    assert stderr =~ String.slice(read_manifest(dir)["content_sha256"], 0, 12)
    assert stderr =~ "/v1/reload"
    refute stdout =~ "Judge: no mesmo pacote"
  end

  test "com o Judge fora do ar, avisa e a carga continua valendo", %{dir: dir} do
    expect(Judge.Mock, :health, fn -> {:error, {:unavailable, :econnrefused}} end)

    %{outcome: :ok, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "o Judge não respondeu (:econnrefused)"
    assert Content.current_version() == "2026.01.01-1"
  end

  test "com o Judge sem pacote, avisa com o motivo", %{dir: dir} do
    no_pack = %{
      status(dir)
      | status: :unavailable,
        pack_version: nil,
        content_sha256: nil,
        problems: ["pacote ausente"]
    }

    expect(Judge.Mock, :health, fn -> {:error, {:no_pack, no_pack}} end)

    %{outcome: :ok, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "o Judge está sem pacote válido: pacote ausente"
  end

  test "com o Judge fora do contrato, avisa", %{dir: dir} do
    expect(Judge.Mock, :health, fn -> {:error, :out_of_contract} end)

    %{outcome: :ok, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "fora do contrato"
  end

  test "a segunda vez diz que nada mudou e confere o Judge de novo", %{dir: dir} do
    expect(Judge.Mock, :health, 2, fn -> {:ok, status(dir)} end)

    run_command(path: dir)
    %{outcome: :ok, stdout: stdout} = run_command(path: dir)

    assert stdout =~ "Nada mudou: o pacote 2026.01.01-1 já está em uso."
    assert stdout =~ "Judge: no mesmo pacote"
  end

  test "um pacote recusado sai com erro, diz o motivo e nem chama o Judge", %{dir: dir} do
    File.write!(Path.join(dir, "cmudict/LICENSE"), "outro")

    %{outcome: :error, stderr: stderr, stdout: stdout} = run_command(path: dir)

    assert stderr =~ "Pacote recusado; o banco não mudou:"
    assert stderr =~ "alterado: cmudict/LICENSE"
    assert stdout == ""
    assert Content.current_version() == nil
  end

  test "um pacote mais antigo diz como voltar de propósito", %{dir: dir} do
    root = Path.dirname(dir)
    newer = write_pack(root, "2026.01.02-1")
    expect(Judge.Mock, :health, fn -> {:ok, status(newer)} end)
    run_command(path: newer)

    %{outcome: :error, stderr: stderr} = run_command(path: dir)

    assert stderr =~ "2026.01.01-1 é mais antigo que 2026.01.02-1"
    assert stderr =~ "--allow-older"
    assert Content.current_version() == "2026.01.02-1"
  end

  test "allow_older chega à carga", %{dir: dir} do
    root = Path.dirname(dir)
    expect(Judge.Mock, :health, 2, fn -> {:ok, status(dir)} end)
    run_command(path: write_pack(root, "2026.01.02-1"))

    %{outcome: :ok} = run_command(path: dir, allow_older: true)

    assert Content.current_version() == "2026.01.01-1"
  end

  describe "Content.judge_status/0" do
    test "sem nenhuma carga, qualquer pacote do Judge é diferente", %{dir: dir} do
      expect(Judge.Mock, :health, fn -> {:ok, status(dir)} end)

      assert {:error, {:different_pack, %{loaded: nil, judge: %{version: "2026.01.01-1"}}}} =
               Content.judge_status()
    end

    test "compara a versão e o content_sha256", %{dir: dir} do
      assert {:ok, %{load: load}} = Content.load_pack(dir)
      loaded = %{version: load.version, content_sha256: load.content_sha256}
      other = %{status(dir) | content_sha256: String.duplicate("1", 64)}

      expect(Judge.Mock, :health, fn -> {:ok, status(dir)} end)
      assert Content.judge_status() == {:ok, loaded}

      expect(Judge.Mock, :health, fn -> {:ok, other} end)

      assert Content.judge_status() ==
               {:error,
                {:different_pack,
                 %{loaded: loaded, judge: %{loaded | content_sha256: other.content_sha256}}}}
    end
  end
end
