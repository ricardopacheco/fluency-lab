defmodule FluencyLab.Content.Loader do
  @moduledoc false
  # Grava um pacote já conferido, numa transação só (regras 2 a 6 da carga, docs/03).
  #
  # `mode: :immediate` pede a vaga de escrita logo no começo. Com o BEGIN comum, a transação começa
  # lendo, e o SQLite recusa na hora, sem esperar o busy_timeout, a passagem para escrita se o app
  # gravou nesse meio-tempo. O comando no Docker é outro processo sobre o mesmo arquivo.

  import Ecto.Query

  alias Ecto.Changeset
  alias FluencyLab.Content.{Card, Item, ItemVersion, Load, Pack, Rule}
  alias FluencyLab.Repo

  @spec run(Pack.t(), keyword()) ::
          {:ok, %{status: :loaded | :unchanged, load: Load.t()}} | {:error, term()}
  def run(%Pack{} = pack, opts) do
    Repo.transaction(fn -> load(pack, opts) end, mode: :immediate)
  rescue
    error in [Exqlite.Error, Ecto.ConstraintError, DBConnection.ConnectionError] ->
      {:error, {:database, Exception.message(error)}}
  end

  defp load(pack, opts) do
    loads = Repo.all(from l in Load, order_by: [desc: l.id])

    case admission(loads, pack, opts) do
      {:unchanged, load} -> %{status: :unchanged, load: load}
      {:error, reason} -> Repo.rollback(reason)
      :new -> write(pack)
    end
  end

  defp admission([], _pack, _opts), do: :new

  defp admission([latest | _] = loads, pack, opts) do
    cond do
      Enum.any?(loads, &(&1.version == pack.version and not same_pack?(&1, pack))) ->
        {:error,
         {:refused,
          [
            "a versão #{pack.version} já foi carregada com outro conteúdo; uma versão nunca se repete"
          ]}}

      latest.version == pack.version ->
        {:unchanged, latest}

      older?(pack, latest) and not Keyword.get(opts, :allow_older, false) ->
        {:error, {:older_pack, %{pack: pack.version, loaded: latest.version}}}

      true ->
        :new
    end
  end

  defp same_pack?(%Load{} = load, %Pack{} = pack) do
    {load.content_sha256, load.judge_code_sha256, load.git_commit} ==
      {pack.content_sha256, pack.judge_code_sha256, pack.git_commit}
  end

  defp older?(%Pack{version: pack_version}, %Load{version: loaded}),
    do: Load.version_order(pack_version) < Load.version_order(loaded)

  defp write(pack) do
    items = Repo.all(Item) |> Repo.preload(:versions) |> Map.new(&{&1.id, &1})
    rules = Repo.all(Rule) |> Map.new(&{&1.id, &1})
    cards = Repo.all(Card) |> Map.new(&{&1.contraction, &1})

    case type_changes(pack, items) do
      [] -> :ok
      problems -> Repo.rollback({:refused, problems})
    end

    item_plan = plan_items(pack.items, items)
    rule_plan = plan_rows(pack.rules, rules, & &1.id, &Rule.content/1)
    card_plan = plan_rows(pack.cards, cards, & &1.contraction, &Card.content/1)

    load =
      Repo.insert!(%Load{
        version: pack.version,
        git_commit: pack.git_commit,
        pack_created_at: pack.pack_created_at,
        content_sha256: pack.content_sha256,
        judge_code_sha256: pack.judge_code_sha256,
        item_count: length(pack.items),
        rule_count: length(pack.rules),
        card_count: length(pack.cards),
        linter_count: pack.linter_count,
        contractions_key_pt: pack.contractions_key_pt,
        contractions_key_en: pack.contractions_key_en,
        changes: %{
          items: summary(item_plan),
          rules: summary(rule_plan),
          cards: summary(card_plan)
        },
        loaded_at: DateTime.utc_now(:second)
      })

    write_items(item_plan, load)
    write_rows(rule_plan, load)
    write_rows(card_plan, load)

    # Lido de novo para `changes` ter a mesma forma de qualquer leitura: chaves em string.
    %{status: :loaded, load: Repo.get!(Load, load.id)}
  end

  # A mudança de sentido é decisão do par e não dá para detectar. A de tipo dá (regra 5).
  defp type_changes(pack, items) do
    for {item, _} <- pack.items,
        known = items[item.id],
        known && known.type != item.type do
      "#{item.id} era #{known.type} e agora é #{item.type}; " <>
        "mudança de tipo pede um ID novo, e o antigo é aposentado"
    end
  end

  # Cada item vira um passo; nada é gravado aqui, porque a carga guarda o resumo do que vai fazer.

  defp plan_items(pack_items, known) do
    present = MapSet.new(pack_items, fn {item, _} -> item.id end)

    steps =
      Enum.map(pack_items, fn {item, version} ->
        case known[item.id] do
          nil -> %{action: :added, item: item, version: version, reactivated?: false}
          %Item{} = old -> plan_known_item(old, version)
        end
      end)

    retiring =
      for {id, %Item{retired_load_id: nil} = old} <- known, not MapSet.member?(present, id) do
        %{action: :retired, item: old}
      end

    steps ++ retiring
  end

  defp plan_known_item(old, version) do
    current = Enum.find(old.versions, &(&1.id == old.current_version_id))
    reactivated? = Item.retired?(old)

    cond do
      ItemVersion.content(current) == ItemVersion.content(version) ->
        %{action: :same, item: old, reactivated?: reactivated?}

      earlier =
          Enum.find(old.versions, &(ItemVersion.content(&1) == ItemVersion.content(version))) ->
        %{action: :changed, item: old, reuse: earlier, reactivated?: reactivated?}

      true ->
        number = old.versions |> Enum.map(& &1.number) |> Enum.max()

        %{
          action: :changed,
          item: old,
          version: version,
          number: number + 1,
          reactivated?: reactivated?
        }
    end
  end

  defp plan_rows(rows, known, key, content) do
    present = MapSet.new(rows, key)

    steps =
      Enum.map(rows, fn row ->
        case known[key.(row)] do
          nil ->
            %{action: :added, row: row, id: key.(row), reactivated?: false}

          old ->
            action = if content.(old) == content.(row), do: :same, else: :changed

            %{
              action: action,
              old: old,
              changes: content.(row),
              id: key.(row),
              reactivated?: not is_nil(old.retired_load_id)
            }
        end
      end)

    retiring =
      for {id, %{retired_load_id: nil} = old} <- known, not MapSet.member?(present, id) do
        %{action: :retired, old: old, id: id}
      end

    steps ++ retiring
  end

  defp summary(steps) do
    ids_of = fn action ->
      steps
      |> Enum.filter(&(&1.action == action))
      |> Enum.map(&step_id/1)
      |> Enum.sort()
    end

    %{
      added: ids_of.(:added),
      changed: ids_of.(:changed),
      retired: ids_of.(:retired),
      reactivated: steps |> Enum.filter(&Map.get(&1, :reactivated?)) |> Enum.map(&step_id/1)
    }
  end

  defp step_id(%{item: item}), do: item.id
  defp step_id(%{id: id}), do: id

  # A escrita. O número da versão começa em 1, e o item aponta a versão atual.

  defp write_items(steps, load), do: Enum.each(steps, &write_item(&1, load))

  defp write_item(%{action: :added, item: item, version: version}, load) do
    item = Repo.insert!(item)
    point_at(item, insert_version(item, version, 1, load), nil)
  end

  defp write_item(%{action: :same, item: item, reactivated?: reactivated?}, _load) do
    if reactivated?, do: Repo.update!(Changeset.change(item, retired_load_id: nil))
  end

  defp write_item(%{action: :changed, reuse: earlier, item: item}, _load),
    do: point_at(item, earlier, nil)

  defp write_item(
         %{action: :changed, item: item, version: version, number: number},
         load
       ) do
    point_at(item, insert_version(item, version, number, load), nil)
  end

  defp write_item(%{action: :retired, item: item}, load),
    do: Repo.update!(Changeset.change(item, retired_load_id: load.id))

  defp insert_version(item, version, number, load) do
    Repo.insert!(%{version | item_id: item.id, number: number, content_load_id: load.id})
  end

  defp point_at(item, version, retired_load_id) do
    item
    |> Changeset.change(current_version_id: version.id, retired_load_id: retired_load_id)
    |> Repo.update!()
  end

  defp write_rows(steps, load), do: Enum.each(steps, &write_row(&1, load))

  defp write_row(%{action: :added, row: row}, _load), do: Repo.insert!(row)

  defp write_row(%{action: :same, old: old, reactivated?: reactivated?}, _load) do
    if reactivated?, do: Repo.update!(Changeset.change(old, retired_load_id: nil))
  end

  defp write_row(%{action: :changed, old: old, changes: changes}, _load) do
    old |> Changeset.change(Map.put(changes, :retired_load_id, nil)) |> Repo.update!()
  end

  defp write_row(%{action: :retired, old: old}, load),
    do: Repo.update!(Changeset.change(old, retired_load_id: load.id))
end
