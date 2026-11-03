defmodule FluencyLab.ContentTest do
  use FluencyLab.DataCase, async: false

  import FluencyLab.ContentFixtures

  alias FluencyLab.Content
  alias FluencyLab.Content.{Card, Item, ItemVersion, Load, Rule}

  setup do
    %{root: packs_root()}
  end

  defp load!(dir, opts \\ []) do
    assert {:ok, %{status: :loaded, load: load}} = Content.load_pack(dir, opts)
    load
  end

  # Tudo o que existe nas tabelas do conteúdo, para comparar antes e depois.
  defp snapshot do
    for schema <- [Load, Item, ItemVersion, Rule, Card] do
      {schema, schema |> Repo.all() |> Enum.sort_by(&Ecto.primary_key(&1))}
    end
  end

  defp empty? do
    Enum.all?([Load, Item, ItemVersion, Rule, Card], &(Repo.aggregate(&1, :count) == 0))
  end

  describe "regra 7: antes de tocar no banco" do
    test "um pacote alterado não deixa nada", %{root: root} do
      dir = write_pack(root, "2026.01.01-1")
      File.write!(Path.join(dir, "cmudict/LICENSE"), "outro")

      assert {:error, {:refused, ["alterado: cmudict/LICENSE"]}} = Content.load_pack(dir)
      assert empty?()
    end

    test "carregar de novo o mesmo pacote, agora alterado, é recusado", %{root: root} do
      dir = write_pack(root, "2026.01.01-1")
      load!(dir)
      before = snapshot()
      File.write!(Path.join(dir, "cmudict/LICENSE"), "outro")

      assert {:error, {:refused, ["alterado: cmudict/LICENSE"]}} = Content.load_pack(dir)
      assert snapshot() == before
    end
  end

  describe "regra 1" do
    test "o pacote inteiro é recusado e nada entra", %{root: root} do
      draft = %{item(:chunk, "T01-009") | "status" => "draft"}
      dir = write_pack(root, "2026.01.01-1", items: [item(:cue_pt, "T01-001"), draft])

      assert {:error, {:refused, [problem]}} = Content.load_pack(dir)
      assert problem =~ "T01-009"
      assert empty?()
    end
  end

  describe "regra 2" do
    test "carregar o mesmo pacote de novo não muda nada, nem cria linha", %{root: root} do
      dir = write_pack(root, "2026.01.01-1")
      load = load!(dir)
      before = snapshot()

      assert {:ok, %{status: :unchanged, load: again}} = Content.load_pack(dir)
      assert again.id == load.id
      assert snapshot() == before
    end

    test "outra ordem de chaves no JSON não é uma versão nova do item", %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      versions = Repo.aggregate(ItemVersion, :count)

      # Uma versão nova do pacote, com o mesmo conteúdo e outra serialização.
      dir = write_pack(root, "2026.01.02-1")
      path = Path.join(dir, "content/packs/week-01/items.jsonl")

      reordered =
        path
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.map_join(fn line ->
          pairs = line |> Jason.decode!() |> Enum.sort(:desc)
          Jason.encode!(Jason.OrderedObject.new(pairs)) <> "\n"
        end)

      File.write!(path, reordered)
      write_manifest(dir, "2026.01.02-1")

      load = load!(dir)
      assert Repo.aggregate(ItemVersion, :count) == versions
      assert load.changes["items"]["changed"] == []
    end

    test "uma versão nova sem mudança no conteúdo registra a carga e só", %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      versions = Repo.aggregate(ItemVersion, :count)

      load = load!(write_pack(root, "2026.01.02-1"))

      assert Repo.aggregate(Load, :count) == 2
      assert Repo.aggregate(ItemVersion, :count) == versions
      assert Content.current_version() == "2026.01.02-1"

      assert load.changes["items"] == %{
               "added" => [],
               "changed" => [],
               "retired" => [],
               "reactivated" => []
             }
    end
  end

  describe "regras 3 e 4: nada se apaga" do
    setup %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      :ok
    end

    test "o item que sai do pacote fica aposentado e continua existindo", %{root: root} do
      first_version_id = Content.get_item("T01-004").current_version_id

      load =
        load!(
          write_pack(root, "2026.01.02-1",
            items: [
              item(:cue_pt, "T01-001"),
              item(:transform, "T01-002"),
              item(:frame, "T01-003")
            ]
          )
        )

      assert load.changes["items"]["retired"] == ["T01-004"]
      assert "T01-004" not in Enum.map(Content.list_active_items(), & &1.id)

      retired = Content.get_item("T01-004")
      assert Item.retired?(retired)
      assert retired.retired_load_id == load.id
      assert retired.current_version.id == first_version_id
      assert Content.get_item_version(first_version_id).accepted == ["Let me think."]
    end

    test "o item que volta é reativado, sem versão nova", %{root: root} do
      without =
        write_pack(root, "2026.01.02-1",
          items: [item(:cue_pt, "T01-001"), item(:transform, "T01-002"), item(:frame, "T01-003")]
        )

      load!(without)
      versions = Repo.aggregate(ItemVersion, :count)

      load = load!(write_pack(root, "2026.01.03-1"))

      assert load.changes["items"]["reactivated"] == ["T01-004"]
      assert "T01-004" in Enum.map(Content.list_active_items(), & &1.id)
      refute Item.retired?(Content.get_item("T01-004"))
      assert Repo.aggregate(ItemVersion, :count) == versions
    end

    test "o item que volta diferente é reativado com versão nova", %{root: root} do
      load!(
        write_pack(root, "2026.01.02-1",
          items: [item(:cue_pt, "T01-001")],
          rules: [rule("R-A")],
          linters: [%{"id" => "LN-A", "rule_id" => "R-A"}]
        )
      )

      changed = %{item(:chunk, "T01-004") | "accepted" => ["Let me think for a second."]}

      load =
        load!(
          write_pack(root, "2026.01.03-1",
            items: [
              item(:cue_pt, "T01-001"),
              item(:transform, "T01-002"),
              item(:frame, "T01-003"),
              changed
            ]
          )
        )

      assert "T01-004" in load.changes["items"]["reactivated"]
      assert "T01-004" in load.changes["items"]["changed"]

      back = Content.get_item("T01-004")
      refute Item.retired?(back)
      assert back.current_version.number == 2
    end

    test "a regra que sai fica aposentada e continua sendo encontrada", %{root: root} do
      frame = %{item(:frame, "T01-003") | "rule_ids" => ["R-A"]}

      items = [
        item(:cue_pt, "T01-001"),
        item(:transform, "T01-002"),
        frame,
        item(:chunk, "T01-004")
      ]

      linters = [%{"id" => "LN-A", "rule_id" => "R-A"}]

      load =
        load!(
          write_pack(root, "2026.01.02-1", items: items, rules: [rule("R-A")], linters: linters)
        )

      assert load.changes["rules"]["retired"] == ["R-B"]
      assert Rule.retired?(Content.get_rule("R-B"))
      refute Rule.retired?(Content.get_rule("R-A"))

      load = load!(write_pack(root, "2026.01.03-1"))
      assert load.changes["rules"]["reactivated"] == ["R-B"]
      refute Rule.retired?(Content.get_rule("R-B"))
    end

    test "a ficha que sai fica aposentada, some da lista e volta", %{root: root} do
      load = load!(write_pack(root, "2026.01.02-1", cards: [card("I'm")]))

      assert load.changes["cards"]["retired"] == ["gonna"]
      assert Card.retired?(Content.get_card("gonna"))
      assert Enum.map(Content.list_active_cards(), & &1.contraction) == ["I'm"]

      load!(write_pack(root, "2026.01.03-1"))
      refute Card.retired?(Content.get_card("gonna"))
      assert Enum.map(Content.list_active_cards(), & &1.contraction) == ["I'm", "gonna"]
    end

    test "o texto de uma regra ou ficha muda no lugar, com o ID igual", %{root: root} do
      changed_rule = %{rule("R-A") | "reminder" => "outro lembrete"}
      changed_card = %{card("I'm") | "sounds_like" => "Aim"}

      load =
        load!(
          write_pack(root, "2026.01.02-1",
            rules: [changed_rule, rule("R-B")],
            cards: [changed_card, card("gonna")]
          )
        )

      assert load.changes["rules"]["changed"] == ["R-A"]
      assert load.changes["cards"]["changed"] == ["I'm"]
      assert Content.get_rule("R-A").reminder == "outro lembrete"
      assert Content.get_card("I'm").sounds_like == "Aim"
    end

    test "o banco recusa apagar à mão o que nunca sai" do
      for table <-
            ~w(content_items content_rules content_cards content_item_versions content_loads) do
        assert_raise Exqlite.Error, ~r/proibido/, fn ->
          Repo.query!("DELETE FROM #{table}")
        end
      end
    end

    test "o banco recusa reescrever uma versão ou uma carga" do
      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!("UPDATE content_item_versions SET theme = 'x'")
      end

      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!("UPDATE content_loads SET version = 'x'")
      end
    end
  end

  describe "regra 5" do
    setup %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      :ok
    end

    test "mudança de forma no mesmo ID cria uma versão nova", %{root: root} do
      old = Content.get_item("T01-001")
      changed = %{item(:cue_pt, "T01-001") | "accepted" => ["I need to sleep."]}

      load =
        load!(
          write_pack(root, "2026.01.02-1",
            items: [
              changed,
              item(:transform, "T01-002"),
              item(:frame, "T01-003"),
              item(:chunk, "T01-004")
            ]
          )
        )

      assert load.changes["items"]["changed"] == ["T01-001"]

      new = Content.get_item("T01-001")
      assert new.current_version.number == 2
      assert new.current_version.accepted == ["I need to sleep."]
      assert new.current_version.content_load_id == load.id
      assert new.current_version_id != old.current_version_id

      # A versão antiga fica como estava, para as tentativas que apontam para ela.
      assert Content.get_item_version(old.current_version_id) == old.current_version
      assert Content.get_item("T01-002").current_version.number == 1
    end

    test "mudar o tema, o registro ou uma nota também é forma", %{root: root} do
      changed = %{item(:chunk, "T01-004") | "notes" => %{}}

      load!(
        write_pack(root, "2026.01.02-1",
          items: [
            item(:cue_pt, "T01-001"),
            item(:transform, "T01-002"),
            item(:frame, "T01-003"),
            changed
          ]
        )
      )

      assert Content.get_item("T01-004").current_version.number == 2
    end

    test "o tipo ter mudado no mesmo ID é recusado, e nada muda", %{root: root} do
      before = snapshot()
      other_type = item(:chunk, "T01-001")

      dir =
        write_pack(root, "2026.01.02-1",
          items: [
            other_type,
            item(:transform, "T01-002"),
            item(:frame, "T01-003"),
            item(:chunk, "T01-004")
          ]
        )

      assert {:error, {:refused, [problem]}} = Content.load_pack(dir)
      assert problem =~ "T01-001 era cue_pt e agora é chunk"
      assert snapshot() == before
      assert Content.current_version() == "2026.01.01-1"
    end

    test "o ID e o número de uma versão não se repetem" do
      version = Content.get_item("T01-001").current_version

      # O gatilho contra o REPLACE recusa antes do índice único (migração *_protect_history.exs).
      assert_raise Exqlite.Error, ~r/content_item_versions: a linha já existe/, fn ->
        Repo.insert!(%{version | id: nil, number: version.number})
      end
    end
  end

  describe "regra 6" do
    test "antes da primeira carga, não há versão em uso" do
      assert Content.current_load() == nil
      assert Content.current_version() == nil
      assert Content.fetch_current_load() == {:error, :no_pack}
    end

    test "fetch_current_load/0 dá a carga em uso, e Load.pack/1, o pacote que o Judge confere", %{
      root: root
    } do
      dir = write_pack(root, "2026.01.01-1")
      load = load!(dir)

      assert Content.fetch_current_load() == {:ok, load}

      assert Load.pack(load) == %{
               version: "2026.01.01-1",
               content_sha256: read_manifest(dir)["content_sha256"]
             }
    end

    test "fetch_active_item/1: o item ativo com a versão atual, ou por que não", %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      load!(write_pack(root, "2026.01.02-1", items: [item(:cue_pt, "T01-001")]))

      assert {:ok, %Item{id: "T01-001", current_version: %ItemVersion{}}} =
               Content.fetch_active_item("T01-001")

      assert Content.fetch_active_item("T01-002") == {:error, :retired_item}
      assert Content.fetch_active_item("T99-999") == {:error, :unknown_item}
    end

    test "cada carga real registra versão, commit e quando foi", %{root: root} do
      moment = DateTime.utc_now(:second)
      load!(write_pack(root, "2026.01.01-1"))
      load!(write_pack(root, "2026.01.02-1"))

      assert [first, second] = Repo.all(from l in Load, order_by: l.id)
      assert first.version == "2026.01.01-1"
      assert second.version == "2026.01.02-1"
      assert second.git_commit == "abcdef0123456789abcdef0123456789abcdef01"
      assert DateTime.compare(second.loaded_at, moment) != :lt
      assert second.pack_created_at == ~U[2026-01-01 12:00:00Z]
      assert second.judge_code_sha256 == String.duplicate("c", 64)
      assert Content.current_version() == "2026.01.02-1"
      assert Content.current_load().id == second.id
    end

    test "a ordem das versões é a do número, e não a do texto" do
      assert Load.version_order("2026.01.01-10") > Load.version_order("2026.01.01-9")
      assert Load.version_order("2026.02.01-1") > Load.version_order("2026.01.31-9")
    end

    test "a mesma versão com outro conteúdo é recusada: uma versão nunca se repete", %{root: root} do
      other_root = packs_root()
      load!(write_pack(root, "2026.01.01-1"))
      before = snapshot()

      dir = write_pack(other_root, "2026.01.01-1", cards: [card("I'd")])

      assert {:error, {:refused, [problem]}} = Content.load_pack(dir)
      assert problem =~ "já foi carregada com outro conteúdo"
      assert snapshot() == before
    end
  end

  describe "pacote mais antigo que o atual" do
    setup %{root: root} do
      old = write_pack(root, "2026.01.01-1")
      load!(old)
      changed = %{item(:cue_pt, "T01-001") | "accepted" => ["I need to sleep."]}

      new =
        write_pack(root, "2026.01.02-1",
          items: [changed, item(:transform, "T01-002"), item(:frame, "T01-003")]
        )

      load!(new)
      %{old: old, new: new}
    end

    test "é recusado, e nada muda", %{old: old} do
      before = snapshot()

      assert {:error, {:older_pack, %{pack: "2026.01.01-1", loaded: "2026.01.02-1"}}} =
               Content.load_pack(old)

      assert snapshot() == before
    end

    test "com allow_older, volta o conteúdo sem criar versão repetida e sem apagar a nova", %{
      old: old
    } do
      newer_version = Content.get_item("T01-001").current_version
      versions = Repo.aggregate(ItemVersion, :count)

      load = load!(old, allow_older: true)

      assert Content.current_version() == "2026.01.01-1"
      assert Repo.aggregate(ItemVersion, :count) == versions
      assert Content.get_item("T01-001").current_version.number == 1
      assert load.changes["items"]["changed"] == ["T01-001"]
      assert load.changes["items"]["reactivated"] == ["T01-004"]
      assert Content.get_item_version(newer_version.id) == newer_version
    end

    test "depois de voltar, o pacote novo entra de novo, com a mesma versão de antes", %{
      old: old,
      new: new
    } do
      load!(old, allow_older: true)
      load!(new)

      assert Content.current_version() == "2026.01.02-1"
      assert Content.get_item("T01-001").current_version.number == 2
      assert Repo.aggregate(Load, :count) == 4
    end
  end

  describe "a transação" do
    test "uma falha no meio de uma carga nova não deixa nada", %{root: root} do
      fail_on_item("T01-003")

      assert {:error, {:database, message}} = Content.load_pack(write_pack(root, "2026.01.01-1"))
      assert message =~ "falha de teste"
      assert empty?()
    end

    test "uma falha no meio da segunda carga deixa tudo como estava", %{root: root} do
      load!(write_pack(root, "2026.01.01-1"))
      before = snapshot()
      fail_on_item("T01-999")

      dir =
        write_pack(root, "2026.01.02-1",
          items: [
            %{item(:cue_pt, "T01-001") | "accepted" => ["I need to sleep."]},
            item(:chunk, "T01-999")
          ]
        )

      assert {:error, {:database, _}} = Content.load_pack(dir)
      assert snapshot() == before
      assert Content.current_version() == "2026.01.01-1"
    end

    # A falha vem do próprio banco, a meio caminho da escrita. O gatilho some com a transação do teste.
    defp fail_on_item(id) do
      Repo.query!("""
      CREATE TRIGGER test_fail BEFORE INSERT ON content_item_versions
      WHEN NEW.item_id = '#{id}'
      BEGIN SELECT RAISE(ABORT, 'falha de teste'); END
      """)
    end
  end

  describe "o que fica guardado" do
    setup %{root: root} do
      %{load: load!(write_pack(root, "2026.01.01-1"))}
    end

    test "cada item, como veio do pacote" do
      for {type, id} <- [
            cue_pt: "T01-001",
            transform: "T01-002",
            frame: "T01-003",
            chunk: "T01-004"
          ] do
        source = item(type, id)
        found = Content.get_item(id)
        version = found.current_version

        assert found.type == type
        assert version.theme == source["theme"]
        assert version.cefr == source["cefr"]
        assert version.ai_generated == source["ai_generated"]
        assert version.prompt == source["prompt"]
        assert version.accepted == source["accepted"]
        assert version.frames == source["frames"]
        assert version.model_answer == source["model_answer"]
        assert version.structure == source["structure"]
        assert version.examples == source["examples"]
        assert version.linters_off == source["linters_off"]
        assert version.rule_ids == source["rule_ids"]
        assert version.registers == source["registers"]
        assert version.notes == source["notes"]
        assert version.source == source["source"]
      end
    end

    test "a fonte e a licença de cada item" do
      version = Content.get_item("T01-001").current_version

      assert version.source["kind"] == "tatoeba"
      assert version.source["en_ids"] == [1]
      assert ItemVersion.license(version) == "CC BY 2.0 FR"

      assert ItemVersion.license(Content.get_item("T01-004").current_version) ==
               "project-authored"
    end

    test "a ordem de accepted é a do pacote, porque a destacada é a primeira neutra" do
      assert Content.get_item("T01-001").current_version.accepted ==
               ["I need to sleep.", "I gotta get some sleep."]
    end

    test "as regras" do
      source = rule("R-A")
      found = Content.get_rule("R-A")

      for field <- ~w(category title cefr week rule_en rule_pt reminder examples wrong sources)a do
        assert Map.fetch!(found, field) == source[Atom.to_string(field)]
      end

      assert found.notes == nil
      assert Content.get_rule("R-NOPE") == nil
    end

    test "as fichas" do
      source = card("I'm")
      found = Content.get_card("I'm")

      for field <-
            ~w(group register full ipa_us ipa_uk sounds_like warnings_en warnings_pt examples wrong rule_ids)a do
        assert Map.fetch!(found, field) == source[Atom.to_string(field)]
      end

      assert found.written == true
      assert found.sounds_like_uk == nil
      assert Content.get_card("nope") == nil
    end

    test "a carga guarda as contagens e a chave de leitura das fichas", %{load: load} do
      assert %{item_count: 4, rule_count: 2, card_count: 2, linter_count: 2} = load
      assert load.contractions_key_pt == ["Acento: marca a sílaba forte."]
      assert load.contractions_key_en == ["Accent: marks the strong syllable."]
      assert load.content_sha256 =~ ~r/^[0-9a-f]{64}$/
      assert load.changes["items"]["added"] == ~w(T01-001 T01-002 T01-003 T01-004)
    end

    test "os ativos vêm em ordem de ID, cada um com a versão atual" do
      items = Content.list_active_items()

      assert Enum.map(items, & &1.id) == ~w(T01-001 T01-002 T01-003 T01-004)
      assert Enum.all?(items, &match?(%ItemVersion{number: 1}, &1.current_version))
    end

    test "um item que não existe é nil" do
      assert Content.get_item("T01-999") == nil
      assert Content.get_item_version(-1) == nil
    end
  end

  describe "pack_path/0" do
    test "é o que a configuração diz" do
      assert Content.pack_path() ==
               Application.fetch_env!(:fluency_lab, Content)[:pack_path]
    end

    test "é o padrão de load_pack quando não se passa pasta", %{root: root} do
      dir = write_pack(root, "2026.01.01-1")
      previous = Application.fetch_env!(:fluency_lab, Content)
      Application.put_env(:fluency_lab, Content, pack_path: dir)
      on_exit(fn -> Application.put_env(:fluency_lab, Content, previous) end)

      assert {:ok, %{status: :loaded}} = Content.load_pack()
    end
  end
end
