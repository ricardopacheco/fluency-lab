defmodule FluencyLab.Content do
  @moduledoc """
  O pacote de conteúdo dentro do banco (docs/03, "Conteúdo"; docs/07, item 53).

  O repositório é a fonte do material, e o app só o carrega: nada aqui edita conteúdo. Um item
  aposentado continua sendo encontrado por `get_item/1`, porque o histórico aponta para ele; só
  `list_active_items/0` o esconde. O mesmo vale para regras e fichas.

  ## Carga

  `load_pack/2` confere o pacote antes de tocar no banco e grava tudo numa transação só. A carga é
  disparada por `mix content.load` ou `FluencyLab.Release.load_content/1`, sem carga automática ao
  subir. A tela Material vai chamar esta mesma função.

  ## Erros de `load_pack/2`

    * `{:refused, problemas}`: pacote alterado, material fora de `reviewed`, linha inválida, mudança
      de tipo ou versão repetida com outro conteúdo. Cada problema diz qual é o arquivo ou o item;
    * `{:older_pack, %{pack: versão, loaded: versão}}`: o pacote é mais antigo que o carregado.
      Um retorno de propósito passa `allow_older: true`;
    * `{:database, mensagem}`: o banco recusou ou ficou ocupado. A carga inteira foi desfeita.
  """

  import Ecto.Query

  alias FluencyLab.Content.{Card, Item, ItemVersion, Load, Loader, Pack, Rule}
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Status
  alias FluencyLab.Repo

  @type load_error ::
          {:refused, [String.t()]}
          | {:older_pack, %{pack: String.t(), loaded: String.t()}}
          | {:database, String.t()}

  @doc """
  Carrega a pasta de pacote `path`; sem ela, a de `CONTENT_PACK`. O link `current` é resolvido uma vez.

  `status: :unchanged` quer dizer que este pacote já é o que está em uso, e nada foi gravado.
  Opções: `allow_older: true` aceita um pacote mais antigo que o carregado.
  """
  @spec load_pack(Path.t() | nil, keyword()) ::
          {:ok, %{status: :loaded | :unchanged, load: Load.t()}} | {:error, load_error()}
  def load_pack(path \\ nil, opts \\ []) do
    with {:ok, pack} <- Pack.read(path || pack_path()) do
      Loader.run(pack, opts)
    end
  end

  @doc "A pasta do pacote que a carga usa por padrão: `CONTENT_PACK` ou `tmp/packs/current`."
  def pack_path, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:pack_path]

  @doc """
  A carga em uso, com a versão, o commit, as contagens (`item_count`, `rule_count`, `card_count` e
  `linter_count`), a chave de leitura das fichas e o que ela mudou. `nil` antes da primeira carga.
  """
  @spec current_load() :: Load.t() | nil
  def current_load, do: Repo.one(from l in Load, order_by: [desc: l.id], limit: 1)

  @doc """
  A carga em uso, como `current_load/0`, ou `{:error, :no_pack}` antes da primeira. O pacote que
  `FluencyLab.Judge.judge/3` recebe sai dela, por `FluencyLab.Content.Load.pack/1`.
  """
  @spec fetch_current_load() :: {:ok, Load.t()} | {:error, :no_pack}
  def fetch_current_load do
    case current_load() do
      nil -> {:error, :no_pack}
      load -> {:ok, load}
    end
  end

  @doc "A versão em uso (regra 6 da carga)."
  @spec current_version() :: String.t() | nil
  def current_version,
    do: Repo.one(from l in Load, order_by: [desc: l.id], limit: 1, select: l.version)

  @doc "O item com a versão atual, em `current_version`, mesmo aposentado."
  @spec get_item(String.t()) :: Item.t() | nil
  def get_item(id), do: Item |> Repo.get(id) |> Repo.preload(:current_version)

  @doc """
  O item que ainda se pratica, com a versão atual em `current_version`. Devolve `{:ok, %Item{}}` ou o
  erro `:unknown_item`, se ele nunca existiu, ou `:retired_item`, se saiu do pacote (regra 4 da carga).
  """
  @spec fetch_active_item(String.t()) :: {:ok, Item.t()} | {:error, :unknown_item | :retired_item}
  def fetch_active_item(id) do
    case get_item(id) do
      nil -> {:error, :unknown_item}
      item -> if Item.retired?(item), do: {:error, :retired_item}, else: {:ok, item}
    end
  end

  @doc "Uma versão exata, a que uma tentativa praticou."
  @spec get_item_version(integer()) :: ItemVersion.t() | nil
  def get_item_version(id), do: Repo.get(ItemVersion, id)

  @doc "Os itens fora da aposentadoria, por ID, cada um com a versão atual."
  @spec list_active_items() :: [Item.t()]
  def list_active_items do
    Repo.all(
      from i in Item,
        where: is_nil(i.retired_load_id),
        join: v in assoc(i, :current_version),
        preload: [current_version: v],
        order_by: i.id
    )
  end

  @doc "A regra, mesmo aposentada."
  @spec get_rule(String.t()) :: Rule.t() | nil
  def get_rule(id), do: Repo.get(Rule, id)

  @doc "A ficha, pela contração (`I'm`), mesmo aposentada."
  @spec get_card(String.t()) :: Card.t() | nil
  def get_card(contraction), do: Repo.get(Card, contraction)

  @doc "As fichas fora da aposentadoria, para a tela de consulta."
  @spec list_active_cards() :: [Card.t()]
  def list_active_cards do
    Repo.all(from c in Card, where: is_nil(c.retired_load_id), order_by: c.contraction)
  end

  @doc """
  Compara o pacote carregado com o do `Judge`, pela versão e pelo `content_sha256` (regra 8 da carga).
  `health/0` não recebe pacote, então a conta é feita aqui. Não chama o `reload` do `Judge`, e não
  desfaz nada.

  Devolve `{:ok, pacote}`, no formato de `FluencyLab.Judge.pack()`, ou o erro
  `{:different_pack, %{loaded: pacote | nil, judge: pacote}}`, `{:no_pack, problemas}`,
  `{:unavailable, motivo}` ou `:out_of_contract`.
  """
  @spec judge_status() ::
          {:ok, Judge.pack()}
          | {:error,
             {:different_pack, %{loaded: Judge.pack() | nil, judge: Judge.pack()}}
             | {:no_pack, [String.t()]}
             | {:unavailable, term()}
             | :out_of_contract}
  def judge_status do
    loaded = with %Load{} = load <- current_load(), do: Load.pack(load)

    case Judge.health() do
      {:ok, %Status{} = status} ->
        case Status.pack(status) do
          ^loaded when is_map(loaded) -> {:ok, loaded}
          judge -> {:error, {:different_pack, %{loaded: loaded, judge: judge}}}
        end

      {:error, {:no_pack, %Status{problems: problems}}} ->
        {:error, {:no_pack, problems}}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
