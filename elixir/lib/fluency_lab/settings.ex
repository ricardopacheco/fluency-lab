defmodule FluencyLab.Settings do
  @moduledoc """
  Os valores configuráveis, com histórico de versões (docs/08, "Configuração de regras de negócio").

  Começa só com o que o drill usa: a pontuação por tentativa, o número de pedidos de repetição e o
  número de palavras da dica das frases-ponte. Os valores iniciais e de onde vêm estão na migração
  que os grava (`priv/repo/migrations/*_create_settings.exs`).

      %{id: id, values: values} = FluencyLab.Settings.current()
      values.chunk_hint_words

  A tentativa guarda `id`, e a primeira versão existe desde a migração, então `current/0` sempre tem o que devolver.
  """

  import Ecto.Query

  alias Ecto.Changeset
  alias FluencyLab.Repo
  alias FluencyLab.Settings.{Values, Version}

  @doc "A versão em vigor, com o `id` e os `values`."
  @spec current() :: Version.t()
  def current, do: Repo.one!(from v in Version, order_by: [desc: v.id], limit: 1)

  @doc "Uma versão pelo `id`."
  @spec get_version(integer()) :: Version.t() | nil
  def get_version(id), do: Repo.get(Version, id)

  @doc "Todas as versões, da mais nova para a mais antiga."
  @spec list_versions() :: [Version.t()]
  def list_versions, do: Repo.all(from v in Version, order_by: [desc: v.id])

  @doc """
  Grava uma versão nova com `attrs` por cima dos valores em vigor, e nunca altera uma antiga.
  Sem nenhuma mudança real, devolve a versão em vigor. Um valor inválido ou desconhecido vira
  `{:error, changeset}`, e nada é gravado.
  """
  @spec update(map()) :: {:ok, Version.t()} | {:error, Changeset.t()}
  def update(attrs) when is_map(attrs) do
    Repo.transaction(
      fn ->
        current = current()
        changeset = current.values |> Values.changeset(attrs) |> reject_unknown(attrs)

        cond do
          not changeset.valid? ->
            Repo.rollback(%{changeset | action: :update})

          changeset.changes == %{} ->
            current

          true ->
            Repo.insert!(%Version{values: Changeset.apply_changes(changeset)})
        end
      end,
      mode: :immediate
    )
  end

  defp reject_unknown(changeset, attrs) do
    unknown = Enum.map(Map.keys(attrs), &to_string/1) -- Values.field_names()

    Enum.reduce(unknown, changeset, fn name, changeset ->
      Changeset.add_error(changeset, :values, "valor desconhecido: #{name}")
    end)
  end
end
