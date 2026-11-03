defmodule FluencyLab.JudgeIntegration do
  @moduledoc """
  O que os testes de `:integration` repetem: o `Judge` real, em `JUDGE_URL`, com o pacote do disco
  (`CONTENT_PACK` ou `tmp/packs/current`) carregado no banco de teste, e o mesmo pacote no serviço.
  """

  import ExUnit.Assertions
  import ExUnit.Callbacks, only: [on_exit: 1]

  alias FluencyLab.Content
  alias FluencyLab.Content.Load
  alias FluencyLab.Judge
  alias FluencyLab.Judge.{HTTP, Status}

  @doc """
  Para `setup`: troca o `Judge.Mock` pelo cliente real até o fim do teste, carrega o pacote do disco e
  confere que o serviço tem o mesmo, pela versão e pelo `content_sha256`.
  """
  def real_judge_with_disk_pack(_context) do
    previous = Application.fetch_env!(:fluency_lab, Judge)
    Application.put_env(:fluency_lab, Judge, impl: HTTP)
    on_exit(fn -> Application.put_env(:fluency_lab, Judge, previous) end)

    assert {:ok, %{status: :loaded, load: load}} = Content.load_pack(Content.pack_path())
    assert {:ok, %Status{} = status} = HTTP.health()

    assert Status.pack(status) == Load.pack(load),
           "o Judge está em #{describe(Status.pack(status))}, e o pacote do disco em " <>
             describe(Load.pack(load))

    :ok
  end

  @doc """
  Aponta o cliente para uma porta fechada, como se o Judge estivesse fora do ar. Devolve a função que
  desfaz, para o teste ligar o Judge de novo no meio; ela também roda no fim do teste, de qualquer jeito.
  """
  def judge_down! do
    previous = Application.fetch_env!(:fluency_lab, HTTP)
    restore = fn -> Application.put_env(:fluency_lab, HTTP, previous) end
    on_exit(restore)

    Application.put_env(
      :fluency_lab,
      HTTP,
      Keyword.put(previous, :base_url, "http://127.0.0.1:1")
    )

    restore
  end

  @doc """
  Se os testes de `:integration` vão rodar nesta chamada do `mix test`. Serve ao corpo de um módulo de
  teste, que compila mesmo quando a tag está fora: assim, ele só chama o serviço quando for preciso.
  """
  def included? do
    ExUnit.configuration()
    |> Keyword.get(:include, [])
    |> Enum.any?(fn
      :integration -> true
      {:integration, _value} -> true
      _other -> false
    end)
  end

  @doc """
  `nil` se uma recarga do Judge não muda nada: o `current` do disco é o pacote que ele já tem, pela versão
  e pelo `content_sha256`. Senão, a razão para não recarregar, que vira o `skip` do teste.
  """
  def reload_skip_reason do
    manifest = Path.join(Content.pack_path(), "manifest.json")

    with {:ok, json} <- File.read(manifest),
         {:ok, %{"version" => version, "content_sha256" => sha}} <- Jason.decode(json),
         disk = %{version: version, content_sha256: sha},
         {:ok, %Status{} = status} <- HTTP.health() do
      if Status.pack(status) == disk,
        do: nil,
        else:
          "a recarga trocaria o pacote do Judge: ele tem #{describe(Status.pack(status))}, e o " <>
            "current do disco é #{describe(disk)}"
    else
      {:error, {:no_pack, %Status{}}} ->
        "o Judge está sem pacote, e a recarga carregaria o do disco"

      _ ->
        "não deu para comparar o current do disco (#{manifest}) com o pacote do Judge"
    end
  end

  defp describe(pack) do
    case pack do
      %{version: version, content_sha256: sha} -> "#{version} (#{String.slice(sha, 0, 12)})"
      nil -> "nenhum pacote"
    end
  end
end
