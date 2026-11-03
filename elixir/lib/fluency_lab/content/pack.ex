defmodule FluencyLab.Content.Pack do
  @moduledoc """
  Lê e confere uma pasta de pacote, sem tocar no banco (regras 1 e 7 da carga, docs/03).

  A conferência segue `verify_pack` de `python/fluency/content/make_pack.py`, menos o
  `judge_code_sha256`, que é do `Judge`. O link `current` é resolvido uma vez, e o que é interpretado são os
  mesmos bytes que tiveram o hash conferido: trocar o link ou um arquivo no meio da leitura não
  mistura duas versões.
  """

  alias FluencyLab.Content.{Card, Item, Rule}
  alias FluencyLab.Judge.Verdict

  @manifest "manifest.json"
  @manifest_keys ~w(version commit created_at content_sha256 judge_code_sha256 files)
  @rules "content/rules/rules.jsonl"
  @cards "content/contractions/contractions.json"
  @linters "content/linters/linters.json"
  @lesson ~r{^content/packs/[^/]+/items\.jsonl$}
  @max_link_hops 8

  @enforce_keys [
    :version,
    :git_commit,
    :pack_created_at,
    :content_sha256,
    :judge_code_sha256,
    :items,
    :rules,
    :cards,
    :linter_count,
    :contractions_key_pt,
    :contractions_key_en
  ]
  defstruct @enforce_keys

  @type t :: %__MODULE__{}

  @doc "O pacote pronto para a carga, ou a lista de problemas que o recusam."
  @spec read(Path.t()) :: {:ok, t()} | {:error, {:refused, [String.t()]}}
  def read(path) do
    with {:ok, manifest, contents} <- verified(path |> Path.expand() |> resolve_link()),
         {:ok, rows} <- decoded(contents),
         :ok <- all_reviewed(rows),
         {:ok, pack} <- built(manifest, rows) do
      {:ok, pack}
    else
      {:error, problems} -> {:error, {:refused, problems}}
    end
  end

  @doc """
  O hash dos pares caminho e `sha256` de `files`, em ordem de caminho: `content_digest` de
  `make_pack.py`. A ordem dos binários em UTF-8 é a dos pontos de código, a mesma do `sorted` do Python.
  """
  def content_digest(files) do
    files
    |> Enum.sort_by(fn {path, _} -> path end)
    |> Enum.map_join(fn {path, %{"sha256" => sha256}} -> "#{path}\0#{sha256}\n" end)
    |> sha256()
  end

  defp resolve_link(path, hops \\ @max_link_hops)
  defp resolve_link(path, 0), do: path

  defp resolve_link(path, hops) do
    case File.read_link(path) do
      {:ok, target} -> target |> Path.expand(Path.dirname(path)) |> resolve_link(hops - 1)
      {:error, _} -> path
    end
  end

  # Regra 7.

  defp verified(dir) do
    with :ok <- directory(dir),
         {found, walk_problems} = walk(dir, ""),
         {:ok, manifest} <- manifest(dir, walk_problems),
         {:ok, contents, file_problems} <- compare_files(dir, found, manifest) do
      version_problems =
        if manifest["version"] == Path.basename(dir) do
          []
        else
          ["a versão #{inspect(manifest["version"])} não é o nome da pasta #{Path.basename(dir)}"]
        end

      digest_problems =
        if content_digest(manifest["files"]) == manifest["content_sha256"],
          do: [],
          else: ["content_sha256 não confere com a lista de arquivos"]

      case version_problems ++ walk_problems ++ file_problems ++ digest_problems do
        [] -> {:ok, manifest, contents}
        problems -> {:error, problems}
      end
    end
  end

  defp directory(dir) do
    case File.lstat(dir) do
      {:ok, %File.Stat{type: :directory}} -> :ok
      _ -> {:error, ["o pacote não existe ou não é uma pasta: #{dir}"]}
    end
  end

  # Não segue link: um link no pacote é um problema, e não um caminho para fora dele.
  defp walk(dir, prefix) do
    case File.ls(dir) do
      {:ok, names} ->
        names
        |> Enum.sort()
        |> Enum.map(&walk_entry(dir, prefix, &1))
        |> Enum.reduce({[], []}, fn {files, problems}, {all_files, all_problems} ->
          {all_files ++ files, all_problems ++ problems}
        end)

      {:error, reason} ->
        {[], ["pasta ilegível: #{prefix} (#{reason})"]}
    end
  end

  defp walk_entry(dir, prefix, name) do
    full = Path.join(dir, name)
    rel = prefix <> name

    case File.lstat(full) do
      {:ok, %File.Stat{type: :regular}} -> {[rel], []}
      {:ok, %File.Stat{type: :directory}} -> walk(full, rel <> "/")
      {:ok, %File.Stat{type: :symlink}} -> {[], ["link simbólico: #{rel}"]}
      {:ok, %File.Stat{type: type}} -> {[], ["não é um arquivo comum: #{rel} (#{type})"]}
      {:error, reason} -> {[], ["ilegível: #{rel} (#{reason})"]}
    end
  end

  defp manifest(dir, walk_problems) do
    if "link simbólico: #{@manifest}" in walk_problems do
      {:error, walk_problems}
    else
      with {:ok, bytes} <- File.read(Path.join(dir, @manifest)),
           {:ok, manifest} when is_map(manifest) <- Jason.decode(bytes) do
        manifest_problems(manifest)
      else
        _ -> {:error, ["#{@manifest} ilegível"]}
      end
    end
  end

  defp manifest_problems(manifest) do
    missing = @manifest_keys -- Map.keys(manifest)
    files = manifest["files"]

    cond do
      missing != [] ->
        {:error, ["#{@manifest} sem #{inspect(missing)}"]}

      not (is_map(files) and Enum.all?(files, &file_entry?/1)) ->
        {:error, ["#{@manifest} malformado: files"]}

      not Verdict.pack_version?(manifest["version"]) ->
        {:error, ["#{@manifest}: a versão #{inspect(manifest["version"])} está fora do formato"]}

      not (is_binary(manifest["commit"]) and sha256?(manifest["content_sha256"]) and
               sha256?(manifest["judge_code_sha256"])) ->
        {:error, ["#{@manifest} malformado: commit ou hashes"]}

      not match?({:ok, _, _}, created_at(manifest)) ->
        {:error, ["#{@manifest} malformado: created_at"]}

      true ->
        {:ok, manifest}
    end
  end

  defp created_at(%{"created_at" => value}) when is_binary(value),
    do: DateTime.from_iso8601(value)

  defp created_at(_), do: :error

  defp file_entry?({_, %{"sha256" => sha256, "bytes" => bytes}}),
    do: sha256?(sha256) and is_integer(bytes) and bytes >= 0

  defp file_entry?(_), do: false

  defp sha256?(value) when is_binary(value), do: Regex.match?(~r/^[0-9a-f]{64}$/, value)
  defp sha256?(_), do: false

  # Só lê o que está nos dois lados: um caminho do manifesto nunca é aberto sem ter sido visto na pasta.
  defp compare_files(dir, found, manifest) do
    listed = Map.keys(manifest["files"])
    found = found -- [@manifest]
    extra = for rel <- Enum.sort(found -- listed), do: "fora do manifesto: #{rel}"
    missing = for rel <- Enum.sort(listed -- found), do: "falta: #{rel}"

    {contents, altered} =
      found
      |> Enum.filter(&Map.has_key?(manifest["files"], &1))
      |> Enum.reduce({%{}, []}, fn rel, {contents, altered} ->
        case read_listed(Path.join(dir, rel), manifest["files"][rel]) do
          {:ok, bytes} -> {Map.put(contents, rel, bytes), altered}
          {:error, :altered} -> {contents, ["alterado: #{rel}" | altered]}
          {:error, reason} -> {contents, ["ilegível: #{rel} (#{reason})" | altered]}
        end
      end)

    {:ok, contents, extra ++ missing ++ Enum.sort(altered)}
  end

  defp read_listed(path, %{"bytes" => size, "sha256" => expected}) do
    with {:ok, bytes} <- File.read(path) do
      if byte_size(bytes) == size and sha256(bytes) == expected,
        do: {:ok, bytes},
        else: {:error, :altered}
    end
  end

  # As linhas do pacote.

  defp decoded(contents) do
    lessons = contents |> Map.keys() |> Enum.filter(&Regex.match?(@lesson, &1)) |> Enum.sort()
    wanted = [@rules, @cards, @linters]
    absent = for rel <- wanted, not Map.has_key?(contents, rel), do: "falta no pacote: #{rel}"
    absent = if lessons == [], do: ["falta no pacote: nenhuma lição"] ++ absent, else: absent

    if absent != [] do
      {:error, absent}
    else
      lesson_rows = Enum.map(lessons, &{&1, jsonl(&1, contents[&1])})
      rule_rows = jsonl(@rules, contents[@rules])
      cards = json(@cards, contents[@cards])
      linters = json(@linters, contents[@linters])

      problems =
        Enum.flat_map(lesson_rows, fn {_, rows} -> errors_of(rows) end) ++
          errors_of(rule_rows) ++ errors_of(cards) ++ errors_of(linters)

      if problems != [] do
        {:error, problems}
      else
        decoded_rows(lesson_rows, rule_rows, cards, linters)
      end
    end
  end

  defp decoded_rows(lesson_rows, {:ok, rule_rows}, {:ok, cards}, {:ok, linters}) do
    with :ok <- no_empty_files(lesson_rows, rule_rows),
         {:ok, card_rows} <- list_field(@cards, cards, "items", &is_map/1),
         {:ok, key_pt} <- list_field(@cards, cards, "key_pt", &is_binary/1),
         {:ok, key_en} <- optional_strings(cards["key_en"]),
         {:ok, linter_rows} <- list_field(@linters, linters, "linters", &is_map/1) do
      {:ok,
       %{
         lessons: Enum.map(lesson_rows, fn {rel, {:ok, rows}} -> {rel, rows} end),
         rules: rule_rows,
         cards: card_rows,
         linter_rows: linter_rows,
         key_pt: key_pt,
         key_en: key_en
       }}
    end
  end

  # Um arquivo vazio aposentaria tudo o que vinha dele, sem ninguém ter pedido.
  defp no_empty_files(lesson_rows, rule_rows) do
    empty =
      for {rel, {:ok, []}} <- [{@rules, {:ok, rule_rows}} | lesson_rows] do
        "#{rel}: não tem nenhuma linha"
      end

    if empty == [], do: :ok, else: {:error, empty}
  end

  defp errors_of({:error, problems}), do: problems
  defp errors_of({:ok, _}), do: []

  defp jsonl(rel, bytes) do
    bytes
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.reject(fn {line, _} -> String.trim(line) == "" end)
    |> Enum.reduce({[], []}, fn {line, number}, {rows, problems} ->
      case Jason.decode(line) do
        {:ok, row} when is_map(row) -> {[row | rows], problems}
        _ -> {rows, ["#{rel}: a linha #{number} não é um objeto JSON" | problems]}
      end
    end)
    |> case do
      {rows, []} -> {:ok, Enum.reverse(rows)}
      {_, problems} -> {:error, Enum.reverse(problems)}
    end
  end

  defp json(rel, bytes) do
    case Jason.decode(bytes) do
      {:ok, decoded} when is_map(decoded) -> {:ok, decoded}
      _ -> {:error, ["#{rel}: não é um objeto JSON"]}
    end
  end

  defp list_field(rel, map, key, element?) do
    case map[key] do
      [_ | _] = list ->
        if Enum.all?(list, element?),
          do: {:ok, list},
          else: {:error, ["#{rel}: #{key} malformado"]}

      _ ->
        {:error, ["#{rel}: #{key} precisa ser uma lista com algo dentro"]}
    end
  end

  defp optional_strings(nil), do: {:ok, nil}
  defp optional_strings(list), do: list_field(@cards, %{"key_en" => list}, "key_en", &is_binary/1)

  # Regra 1.

  defp all_reviewed(rows) do
    groups =
      Enum.map(rows.lessons, fn {rel, lesson} -> {rel, "id", lesson} end) ++
        [{@rules, "id", rows.rules}, {@cards, "contraction", rows.cards}]

    problems =
      for {rel, key, group} <- groups, row <- group, row["status"] != "reviewed" do
        status = if row["status"], do: inspect(row["status"]), else: "sem status"
        "#{rel}: #{row_name(row, key)} está em #{status}, não em \"reviewed\""
      end

    if problems == [], do: :ok, else: {:error, problems}
  end

  defp row_name(row, key) do
    case Map.get(row, key, "?") do
      name when is_binary(name) -> name
      other -> inspect(other)
    end
  end

  # As structs, com tudo o que a carga precisa saber sobre elas.

  defp built(manifest, rows) do
    item_results =
      for {rel, lesson} <- rows.lessons, row <- lesson do
        {rel, row_name(row, "id"), Item.from_pack(row)}
      end

    rule_results = for row <- rows.rules, do: {@rules, row_name(row, "id"), Rule.from_pack(row)}

    card_results =
      for row <- rows.cards, do: {@cards, row_name(row, "contraction"), Card.from_pack(row)}

    linter_problems = linter_problems(rows.linter_rows)

    row_problems =
      for {rel, name, {:error, problems}} <- item_results ++ rule_results ++ card_results,
          problem <- problems do
        "#{rel}: #{name}: #{problem}"
      end

    items = for {_, _, {:ok, pair}} <- item_results, do: pair
    rules = for {_, _, {:ok, rule}} <- rule_results, do: rule
    cards = for {_, _, {:ok, card}} <- card_results, do: card

    problems =
      row_problems ++
        linter_problems ++
        duplicates("itens", Enum.map(items, fn {item, _} -> item.id end)) ++
        duplicates("regras", Enum.map(rules, & &1.id)) ++
        duplicates("fichas", Enum.map(cards, & &1.contraction)) ++
        dangling_rules(items, rules, cards, rows.linter_rows)

    if problems != [] do
      {:error, problems}
    else
      {:ok, created_at, _} = created_at(manifest)

      {:ok,
       %__MODULE__{
         version: manifest["version"],
         git_commit: manifest["commit"],
         pack_created_at: DateTime.truncate(created_at, :second),
         content_sha256: manifest["content_sha256"],
         judge_code_sha256: manifest["judge_code_sha256"],
         items: items,
         rules: rules,
         cards: cards,
         linter_count: length(rows.linter_rows),
         contractions_key_pt: rows.key_pt,
         contractions_key_en: rows.key_en
       }}
    end
  end

  defp linter_problems(linters) do
    for linter <- linters, not is_binary(linter["rule_id"]) do
      "#{@linters}: #{row_name(linter, "id")}: sem rule_id"
    end
  end

  defp duplicates(label, ids) do
    for {id, count} <- Enum.frequencies(ids), count > 1, do: "#{label} com ID repetido: #{id}"
  end

  # A dica e o feedback buscam a regra pelo ID: uma referência sem regra só apareceria na frente do usuário.
  defp dangling_rules(items, rules, cards, linters) do
    known = MapSet.new(rules, & &1.id)

    references =
      Enum.flat_map(items, fn {item, version} -> Enum.map(version.rule_ids, &{item.id, &1}) end) ++
        Enum.flat_map(cards, fn card -> Enum.map(card.rule_ids, &{card.contraction, &1}) end) ++
        Enum.map(linters, &{&1["id"], &1["rule_id"]})

    for {owner, rule_id} <- references, is_binary(rule_id), not MapSet.member?(known, rule_id) do
      "#{owner} cita a regra #{rule_id}, que não está no pacote"
    end
  end

  defp sha256(data), do: :crypto.hash(:sha256, data) |> Base.encode16(case: :lower)
end
