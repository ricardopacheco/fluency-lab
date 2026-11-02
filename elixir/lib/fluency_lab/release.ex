defmodule FluencyLab.Release do
  @moduledoc """
  Os comandos da release, para `bin/fluency_lab eval`, onde o app não está iniciado.

      docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"

  O comando sobe só o banco, roda as migrações que faltarem (com o app de pé, nunca falta nenhuma) e
  divide o arquivo com o app em execução: o SQLite em WAL deixa os dois processos conviverem.
  """

  alias FluencyLab.Content.Command

  @doc """
  Carrega o pacote de `CONTENT_PACK`, como `FluencyLab.Content.load_pack/2`. Opções: `:path` e
  `allow_older: true`. Com o pacote recusado, encerra com o código de saída 1.
  """
  def load_content(opts \\ []) do
    case Command.run(opts) do
      :ok -> :ok
      :error -> System.halt(1)
    end
  end
end
