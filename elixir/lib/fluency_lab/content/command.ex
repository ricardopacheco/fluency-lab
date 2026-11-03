defmodule FluencyLab.Content.Command do
  @moduledoc false
  # O comando de carga: o mesmo em `mix content.load` e em `FluencyLab.Release.load_content/1`.

  alias FluencyLab.Content
  alias FluencyLab.Content.Load
  alias FluencyLab.Repo

  @reload_hint " Para ele ler o pacote: curl -X POST <endereço do Judge>/v1/reload"

  @doc "Sobe só o banco, sem o app, e carrega. Devolve `:ok` ou `:error`; o aviso sobre o `Judge` não é erro."
  def run(opts) do
    Application.ensure_loaded(:fluency_lab)
    {:ok, _} = Application.ensure_all_started(:req)

    result =
      Ecto.Migrator.with_repo(
        Repo,
        fn repo ->
          Ecto.Migrator.run(repo, :up, all: true, log: false)
          load_and_report(opts)
        end,
        # Uma conexão só: duas, num arquivo novo, disputam a passagem para WAL e registram um erro à toa.
        mode: :temporary,
        pool_size: 1
      )

    case result do
      {:ok, outcome, _started} ->
        outcome

      {:error, reason} ->
        IO.puts(:stderr, "Não consegui abrir o banco: #{inspect(reason)}")
        :error
    end
  end

  @doc false
  def load_and_report(opts) do
    {path, opts} = Keyword.pop(opts, :path)

    case Content.load_pack(path, opts) do
      {:ok, result} ->
        report_loaded(result)
        report_judge()
        :ok

      {:error, reason} ->
        report_refused(reason)
        :error
    end
  end

  defp report_loaded(%{status: :unchanged, load: load}) do
    IO.puts("Nada mudou: o pacote #{load.version} já está em uso.")
  end

  defp report_loaded(%{status: :loaded, load: %Load{} = load}) do
    IO.puts(
      "Pacote #{load.version} carregado (commit #{String.slice(load.git_commit, 0, 7)}): " <>
        "#{load.item_count} itens, #{load.rule_count} regras, #{load.card_count} fichas " <>
        "e #{load.linter_count} regras fixas."
    )

    for {label, key} <- [{"Itens", "items"}, {"Regras", "rules"}, {"Fichas", "cards"}] do
      IO.puts("  #{label}: #{changes_line(load.changes[key])}")
    end
  end

  defp changes_line(changes) do
    [
      {"novos", "added"},
      {"alterados", "changed"},
      {"aposentados", "retired"},
      {"reativados", "reactivated"}
    ]
    |> Enum.map_join(", ", fn {label, key} -> "#{length(changes[key])} #{label}" end)
  end

  defp report_refused({:refused, problems}) do
    IO.puts(:stderr, "Pacote recusado; o banco não mudou:")
    Enum.each(problems, &IO.puts(:stderr, "  " <> &1))
  end

  defp report_refused({:older_pack, %{pack: pack, loaded: loaded}}) do
    IO.puts(
      :stderr,
      "Pacote recusado; o banco não mudou: #{pack} é mais antigo que #{loaded}, o que está em uso. " <>
        "Para voltar de propósito, use a opção de aceitar um pacote antigo " <>
        "(--allow-older no mix ou allow_older: true na release)."
    )
  end

  defp report_refused({:database, message}) do
    IO.puts(:stderr, "A carga foi desfeita; o banco não mudou: #{message}")
  end

  # Regra 8 da carga: a carga vale de qualquer jeito, e quem decide recarregar o Judge é o usuário.
  defp report_judge do
    case Content.judge_status() do
      {:ok, %{version: version}} ->
        IO.puts("Judge: no mesmo pacote, #{version}.")

      {:error, {:different_pack, %{loaded: loaded, judge: judge}}} ->
        warn(different_pack(loaded, judge) <> @reload_hint)

      {:error, {:no_pack, problems}} ->
        warn("o Judge está sem pacote válido: #{Enum.join(problems, "; ")}")

      {:error, {:unavailable, reason}} ->
        warn("o Judge não respondeu (#{inspect(reason)}). Confira a versão dele quando subir.")

      {:error, :out_of_contract} ->
        warn("a resposta do Judge está fora do contrato.")
    end
  end

  defp different_pack(%{version: same, content_sha256: loaded}, %{
         version: same,
         content_sha256: judge
       }) do
    "o Judge tem a versão #{same} com outro conteúdo (content_sha256 #{short(judge)}, e o do app é " <>
      "#{short(loaded)}). Nada é julgado até os dois pacotes coincidirem."
  end

  defp different_pack(loaded, judge) do
    "o Judge está na versão #{judge.version}, e o app carregou a #{loaded && loaded.version}. Nada é " <>
      "julgado até as duas coincidirem."
  end

  defp short(sha), do: String.slice(sha, 0, 12)

  defp warn(message), do: IO.puts(:stderr, "Aviso: " <> message)
end
