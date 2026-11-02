defmodule FluencyLab.Content.PackTest do
  @moduledoc "Regras 1 e 7 da carga: a conferência é feita antes de abrir o banco, sem banco nenhum."
  use ExUnit.Case, async: true

  import FluencyLab.ContentFixtures

  alias FluencyLab.Content.Pack

  setup do
    root = packs_root()
    %{root: root, dir: write_pack(root, "2026.01.01-1")}
  end

  defp refused(dir) do
    assert {:error, {:refused, problems}} = Pack.read(dir)
    problems
  end

  test "um pacote correto passa e traz tudo", %{dir: dir} do
    assert {:ok, %Pack{} = pack} = Pack.read(dir)
    assert pack.version == "2026.01.01-1"
    assert length(pack.items) == 4
    assert length(pack.rules) == 2
    assert length(pack.cards) == 2
    assert pack.linter_count == 2
  end

  describe "o digest" do
    test "é o mesmo do Python, inclusive com caminho fora do ASCII" do
      # Calculado com fluency.content.make_pack.content_digest, para não vir do código testado.
      files = %{
        "b/é.txt" => %{"sha256" => "bb", "bytes" => 1},
        "a.txt" => %{"sha256" => "aa", "bytes" => 1},
        "b/z.txt" => %{"sha256" => "cc", "bytes" => 1}
      }

      assert Pack.content_digest(files) ==
               "4ec3190a2a86e62de1a1ea8bcabc9493b443375ae7695c6c109d00b36d08e755"
    end
  end

  describe "o link current" do
    test "é resolvido e a versão vem da pasta de verdade", %{root: root, dir: dir} do
      File.ln_s!("2026.01.01-1", Path.join(root, "current"))
      assert {:ok, %Pack{version: "2026.01.01-1"}} = Pack.read(Path.join(root, "current"))
      assert {:ok, _} = Pack.read(dir)
    end

    test "um link quebrado é recusado", %{root: root} do
      File.ln_s!("2099.01.01-1", Path.join(root, "broken"))
      assert [problem] = refused(Path.join(root, "broken"))
      assert problem =~ "o pacote não existe"
    end
  end

  describe "regra 7: recusa" do
    test "pasta que não existe", %{root: root} do
      assert [problem] = refused(Path.join(root, "nope"))
      assert problem =~ "o pacote não existe"
    end

    test "arquivo alterado, mesmo com o mesmo tamanho", %{dir: dir} do
      path = Path.join(dir, "content/rules/rules.jsonl")
      bytes = File.read!(path)
      File.write!(path, String.replace(bytes, "The rule.", "The ruLe."))
      assert refused(dir) == ["alterado: content/rules/rules.jsonl"]
    end

    test "arquivo a mais", %{dir: dir} do
      File.write!(Path.join(dir, "content/extra.json"), "{}")
      assert refused(dir) == ["fora do manifesto: content/extra.json"]
    end

    test "arquivo a menos", %{dir: dir} do
      File.rm!(Path.join(dir, "cmudict/LICENSE"))
      assert refused(dir) == ["falta: cmudict/LICENSE"]
    end

    test "link simbólico para um arquivo", %{dir: dir} do
      File.ln_s!("LICENSE", Path.join(dir, "cmudict/other"))
      assert refused(dir) == ["link simbólico: cmudict/other"]
    end

    test "link simbólico para uma pasta, sem entrar nela", %{dir: dir} do
      File.ln_s!("../content", Path.join(dir, "cmudict/folder"))
      assert refused(dir) == ["link simbólico: cmudict/folder"]
    end

    test "manifesto que é um link", %{dir: dir} do
      File.rename!(Path.join(dir, "manifest.json"), Path.join(dir, "real.json"))
      File.ln_s!("real.json", Path.join(dir, "manifest.json"))
      assert "link simbólico: manifest.json" in refused(dir)
    end

    test "bytes errados no manifesto", %{dir: dir} do
      manifest = read_manifest(dir)
      manifest = put_in(manifest, ["files", "cmudict/LICENSE", "bytes"], 999)
      write_raw_manifest(dir, manifest)
      assert refused(dir) == ["alterado: cmudict/LICENSE"]
    end

    test "sha256 errado no manifesto, que também quebra o content_sha256", %{dir: dir} do
      manifest = read_manifest(dir)
      other = String.duplicate("0", 64)
      manifest = put_in(manifest, ["files", "cmudict/LICENSE", "sha256"], other)
      write_raw_manifest(dir, manifest)

      assert refused(dir) == [
               "alterado: cmudict/LICENSE",
               "content_sha256 não confere com a lista de arquivos"
             ]
    end

    test "content_sha256 errado", %{dir: dir} do
      write_raw_manifest(dir, %{
        read_manifest(dir)
        | "content_sha256" => String.duplicate("0", 64)
      })

      assert refused(dir) == ["content_sha256 não confere com a lista de arquivos"]
    end

    test "versão diferente do nome da pasta", %{dir: dir} do
      write_raw_manifest(dir, %{read_manifest(dir) | "version" => "2026.01.01-2"})
      assert [problem] = refused(dir)
      assert problem =~ "não é o nome da pasta 2026.01.01-1"
    end

    test "versão fora do formato", %{root: root} do
      dir = write_pack(root, "latest")
      assert [problem] = refused(dir)
      assert problem =~ "fora do formato"
    end

    test "manifesto ausente", %{dir: dir} do
      File.rm!(Path.join(dir, "manifest.json"))
      assert refused(dir) == ["manifest.json ilegível"]
    end

    test "manifesto que não é JSON", %{dir: dir} do
      File.write!(Path.join(dir, "manifest.json"), "{ nope")
      assert refused(dir) == ["manifest.json ilegível"]
    end

    test "manifesto sem uma chave", %{dir: dir} do
      write_raw_manifest(dir, Map.delete(read_manifest(dir), "commit"))
      assert refused(dir) == [~s(manifest.json sem ["commit"])]
    end

    test "manifesto com files de outro formato", %{dir: dir} do
      write_raw_manifest(dir, %{read_manifest(dir) | "files" => %{"a" => "b"}})
      assert refused(dir) == ["manifest.json malformado: files"]
    end

    test "created_at inválido", %{dir: dir} do
      write_raw_manifest(dir, %{read_manifest(dir) | "created_at" => "ontem"})
      assert refused(dir) == ["manifest.json malformado: created_at"]
    end

    test "um caminho do manifesto que sai do pacote nunca é aberto", %{dir: dir} do
      manifest = read_manifest(dir)
      fake = %{"sha256" => String.duplicate("0", 64), "bytes" => 1}
      write_raw_manifest(dir, put_in(manifest, ["files", "../../outside"], fake))
      problems = refused(dir)
      assert "falta: ../../outside" in problems
    end

    test "o judge_code_sha256 não é conferido aqui, porque é do Judge", %{root: root} do
      dir = write_pack(root, "2026.01.01-2")
      write_manifest(dir, "2026.01.01-2", %{"judge_code_sha256" => String.duplicate("d", 64)})
      assert {:ok, _} = Pack.read(dir)
    end
  end

  describe "regra 1: recusa o pacote inteiro e diz qual" do
    test "item em draft", %{root: root} do
      draft = %{item(:chunk, "T01-009") | "status" => "draft"}
      dir = write_pack(root, "2026.01.01-3", items: [item(:cue_pt, "T01-001"), draft])

      assert refused(dir) == [
               ~s(content/packs/week-01/items.jsonl: T01-009 está em "draft", não em "reviewed")
             ]
    end

    test "regra em draft", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3",
          rules: [rule("R-A"), %{rule("R-B") | "status" => "draft"}]
        )

      assert refused(dir) == [
               ~s(content/rules/rules.jsonl: R-B está em "draft", não em "reviewed")
             ]
    end

    test "ficha em draft", %{root: root} do
      dir = write_pack(root, "2026.01.01-3", cards: [%{card("I'd") | "status" => "draft"}])

      assert refused(dir) == [
               ~s(content/contractions/contractions.json: I'd está em "draft", não em "reviewed")
             ]
    end

    test "item sem status", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3", items: [Map.delete(item(:chunk, "T01-009"), "status")])

      assert refused(dir) == [
               "content/packs/week-01/items.jsonl: T01-009 está em sem status, não em \"reviewed\""
             ]
    end

    test "todos aparecem, e não só o primeiro", %{root: root} do
      items = [
        %{item(:chunk, "T01-008") | "status" => "draft"},
        %{item(:chunk, "T01-009") | "status" => "draft"}
      ]

      dir = write_pack(root, "2026.01.01-3", items: items)
      assert [_, _] = refused(dir)
    end
  end

  describe "linhas que o app não saberia guardar" do
    test "item sem licença na fonte", %{root: root} do
      item = item(:chunk, "T01-009")
      item = %{item | "source" => Map.delete(item["source"], "license")}
      dir = write_pack(root, "2026.01.01-3", items: [item])
      assert [problem] = refused(dir)
      assert problem =~ "T01-009: source sem licença"
    end

    test "tipo desconhecido", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3",
          items: [%{item(:chunk, "T01-009") | "type" => "dictation"}]
        )

      assert [problem] = refused(dir)
      assert problem =~ "T01-009: type tem um valor inválido"
    end

    test "campo desconhecido, que se perderia em silêncio", %{root: root} do
      item = Map.put(item(:chunk, "T01-009"), "hint", "Say it.")
      dir = write_pack(root, "2026.01.01-3", items: [item])
      assert [problem] = refused(dir)
      assert problem =~ "T01-009: campo desconhecido: hint"
    end

    test "campo de outro tipo", %{root: root} do
      item = Map.put(item(:chunk, "T01-009"), "frames", ["Let me think."])
      dir = write_pack(root, "2026.01.01-3", items: [item])
      assert [problem] = refused(dir)
      assert problem =~ "T01-009: campo desconhecido: frames"
    end

    test "pista sem a chave do tipo", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3",
          items: [%{item(:chunk, "T01-009") | "prompt" => %{"pt" => "x"}}]
        )

      assert [problem] = refused(dir)
      assert problem =~ "T01-009: prompt sem a chave situation_pt"
    end

    test "frase-ponte sem formas aceitas", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3", items: [%{item(:chunk, "T01-009") | "accepted" => []}])

      assert [problem] = refused(dir)
      assert problem =~ "T01-009: accepted não pode ser vazio"
    end

    test "ID repetido", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3",
          items: [item(:chunk, "T01-009"), item(:chunk, "T01-009")]
        )

      assert refused(dir) == ["itens com ID repetido: T01-009"]
    end

    test "regra citada que não está no pacote", %{root: root} do
      dir =
        write_pack(root, "2026.01.01-3",
          rules: [rule("R-A")],
          linters: [%{"id" => "LN-A", "rule_id" => "R-A"}]
        )

      problems = refused(dir)
      assert Enum.any?(problems, &(&1 =~ "T01-003 cita a regra R-B"))
    end

    test "ficha com áudio preenchido, enquanto o formato não existe", %{root: root} do
      dir = write_pack(root, "2026.01.01-3", cards: [%{card("I'd") | "audio" => "x.mp3"}])
      assert [problem] = refused(dir)
      assert problem =~ "I'd: audio preenchido"
    end

    test "linha que não é JSON", %{root: root} do
      dir = write_pack(root, "2026.01.01-3")
      path = Path.join(dir, "content/rules/rules.jsonl")
      File.write!(path, File.read!(path) <> "{ nope\n")
      write_manifest(dir, "2026.01.01-3")
      assert [problem] = refused(dir)
      assert problem =~ "rules.jsonl: a linha 3 não é um objeto JSON"
    end

    test "pacote sem lição", %{root: root} do
      dir = write_pack(root, "2026.01.01-3")
      File.rm!(Path.join(dir, "content/packs/week-01/items.jsonl"))
      write_manifest(dir, "2026.01.01-3")
      assert refused(dir) == ["falta no pacote: nenhuma lição"]
    end

    test "lição vazia, que aposentaria tudo", %{root: root} do
      dir = write_pack(root, "2026.01.01-3", items: [])
      assert refused(dir) == ["content/packs/week-01/items.jsonl: não tem nenhuma linha"]
    end

    test "ficha que não é um objeto", %{root: root} do
      dir = write_pack(root, "2026.01.01-3", cards: ["I'm"])
      assert refused(dir) == ["content/contractions/contractions.json: items malformado"]
    end
  end
end
