defmodule Mix.Tasks.Content.Load do
  @shortdoc "Carrega o pacote de conteúdo no banco"
  @moduledoc """
  Carrega o pacote de conteúdo no banco (docs/03, "Regras da carga").

      mix content.load
      mix content.load --path ../tmp/packs/2026.10.31-2
      mix content.load --allow-older

  Sem `--path`, usa `CONTENT_PACK` ou, na falta dela, `tmp/packs/current` do repositório. Depois de
  carregar, avisa se o `Judge` estiver noutra versão ou fora do ar; isso não desfaz a carga. Com o
  pacote recusado, sai com o código 1 e o banco não muda.
  """
  use Mix.Task

  alias FluencyLab.Content.Command

  @impl Mix.Task
  def run(args) do
    {opts, _} = OptionParser.parse!(args, strict: [path: :string, allow_older: :boolean])
    Mix.Task.run("app.config")

    # Em desenvolvimento, o Ecto registra cada consulta: centenas de linhas na frente do resultado.
    Logger.configure(level: :warning)

    case Command.run(opts) do
      :ok -> :ok
      :error -> exit({:shutdown, 1})
    end
  end
end
