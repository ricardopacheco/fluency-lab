defmodule FluencyLab.ContentFixtures do
  @moduledoc """
  Pacotes pequenos, gravados em `tmp/elixir-test/`, com manifesto correto. O hash aqui é calculado
  à parte, sem usar `FluencyLab.Content.Pack`, para um erro lá não se esconder nos testes.

  O texto é só dado de teste e nunca chega a um banco de verdade.
  """

  @commit "abcdef0123456789abcdef0123456789abcdef01"
  @judge_code String.duplicate("c", 64)

  @doc "Uma pasta só deste teste, apagada no fim."
  def packs_root do
    root =
      Path.expand(
        "../../../tmp/elixir-test/packs-#{System.unique_integer([:positive])}",
        __DIR__
      )

    File.mkdir_p!(root)
    ExUnit.Callbacks.on_exit(fn -> File.rm_rf!(root) end)
    root
  end

  def item(:cue_pt, id) do
    Map.merge(common(id, "cue_pt"), %{
      "rule_ids" => ["R-A"],
      "prompt" => %{"pt" => "Eu preciso dormir."},
      "accepted" => ["I need to sleep.", "I gotta get some sleep."],
      "source" => %{
        "kind" => "tatoeba",
        "license" => "CC BY 2.0 FR",
        "en_ids" => [1],
        "pt_id" => 2
      },
      "registers" => %{"I need to sleep." => "neutral", "I gotta get some sleep." => "informal"}
    })
  end

  def item(:transform, id) do
    Map.merge(common(id, "transform"), %{
      "rule_ids" => ["R-A"],
      "prompt" => %{"from" => "I work at home.", "cue" => "(she)"},
      "accepted" => ["She works at home."],
      "source" => %{"kind" => "derived", "license" => "CC BY 2.0 FR", "base_en_id" => 3},
      "registers" => %{"She works at home." => "neutral"}
    })
  end

  def item(:frame, id) do
    Map.merge(common(id, "frame"), %{
      "ai_generated" => true,
      "rule_ids" => ["R-B"],
      "prompt" => %{"question" => "What do you do?"},
      "frames" => ["I'm (a|an) {JOB}."],
      "model_answer" => "I'm a developer.",
      "structure" => ["I'm a/an [job]."],
      "examples" => ["I'm a teacher."],
      "linters_off" => ["LN-B"],
      "source" => %{"kind" => "authored", "license" => "project-authored", "by" => "claude"},
      "registers" => %{"I'm a developer." => "neutral", "I'm a teacher." => "neutral"}
    })
  end

  def item(:chunk, id) do
    Map.merge(common(id, "chunk"), %{
      "ai_generated" => true,
      "prompt" => %{"situation_pt" => "Você precisa de um segundo."},
      "accepted" => ["Let me think."],
      "source" => %{"kind" => "authored", "license" => "project-authored", "by" => "claude"},
      "registers" => %{"Let me think." => "neutral"},
      "notes" => %{"Let me think." => %{"en" => "A note.", "pt" => "Uma nota."}}
    })
  end

  defp common(id, type) do
    %{
      "id" => id,
      "type" => type,
      "theme" => "routine_home",
      "rule_ids" => [],
      "cefr" => "A1",
      "ai_generated" => false,
      "notes" => %{},
      "status" => "reviewed"
    }
  end

  def rule(id) do
    %{
      "id" => id,
      "category" => "grammar",
      "title" => "Title of #{id}",
      "cefr" => "A1",
      "week" => 1,
      "rule_en" => "The rule.",
      "rule_pt" => "A regra.",
      "reminder" => "he/she/it → verb + s",
      "examples" => ["He works."],
      "wrong" => [%{"wrong" => "He work.", "right" => "He works."}],
      "status" => "reviewed",
      "sources" => ["https://example.org/rule"]
    }
  end

  def card(contraction) do
    %{
      "contraction" => contraction,
      "group" => "be",
      "register" => "standard",
      "full" => ["I am"],
      "ipa_us" => ["/aɪm/"],
      "ipa_uk" => ["/aɪm/"],
      "sounds_like" => "Áim",
      "warnings_en" => ["A warning."],
      "warnings_pt" => ["Um aviso."],
      "examples" => ["I'm tired."],
      "wrong" => [%{"wrong" => "I tired.", "right" => "I'm tired."}],
      "rule_ids" => ["R-A"],
      "audio" => nil,
      "status" => "reviewed"
    }
  end

  @doc "O conteúdo de sempre: um item de cada tipo, duas regras, duas fichas e duas regras fixas."
  def content do
    %{
      items: [
        item(:cue_pt, "T01-001"),
        item(:transform, "T01-002"),
        item(:frame, "T01-003"),
        item(:chunk, "T01-004")
      ],
      rules: [rule("R-A"), rule("R-B")],
      cards: [card("I'm"), card("gonna")],
      linters: [%{"id" => "LN-A", "rule_id" => "R-A"}, %{"id" => "LN-B", "rule_id" => "R-B"}],
      key_pt: ["Acento: marca a sílaba forte."],
      key_en: ["Accent: marks the strong syllable."]
    }
  end

  @doc """
  Grava o pacote em `root/version` e devolve a pasta. `content` passa por cima de `content/0`.
  """
  def write_pack(root, version, content \\ %{}) do
    content = Map.merge(content(), Map.new(content))
    dir = Path.join(root, version)

    write_files(dir, %{
      "cmudict/LICENSE" => "BSD",
      "cmudict/cmudict.dict" => "a AH0\n",
      "content/frames/slots.json" => "{\"slots\":{}}",
      "content/linters/lexicon.json" => "{\"lists\":{}}",
      "content/linters/linters.json" => Jason.encode!(%{"linters" => content.linters}),
      "content/rules/rules.jsonl" => jsonl(content.rules),
      "content/packs/week-01/items.jsonl" => jsonl(content.items),
      "content/contractions/contractions.json" =>
        Jason.encode!(%{
          "note" => "Texto livre.",
          "key_pt" => content.key_pt,
          "key_en" => content.key_en,
          "items" => content.cards
        })
    })

    write_manifest(dir, version)
    dir
  end

  @doc "Grava o manifesto correto para o que está na pasta agora."
  def write_manifest(dir, version, overrides \\ %{}) do
    files =
      dir
      |> list_files()
      |> Enum.reject(&(&1 == "manifest.json"))
      |> Map.new(fn rel ->
        bytes = File.read!(Path.join(dir, rel))
        {rel, %{"sha256" => sha256(bytes), "bytes" => byte_size(bytes)}}
      end)

    manifest =
      Map.merge(
        %{
          "version" => version,
          "commit" => @commit,
          "created_at" => "2026-01-01T12:00:00Z",
          "content_sha256" => digest(files),
          "judge_code_sha256" => @judge_code,
          "files" => files
        },
        overrides
      )

    File.write!(Path.join(dir, "manifest.json"), Jason.encode!(manifest))
  end

  def read_manifest(dir), do: dir |> Path.join("manifest.json") |> File.read!() |> Jason.decode!()

  def write_raw_manifest(dir, manifest),
    do: File.write!(Path.join(dir, "manifest.json"), Jason.encode!(manifest))

  def sha256(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)

  # O formato de content_digest em python/fluency/content/make_pack.py.
  defp digest(files) do
    files
    |> Map.keys()
    |> Enum.sort()
    |> Enum.map(&[&1, 0, files[&1]["sha256"], "\n"])
    |> IO.iodata_to_binary()
    |> sha256()
  end

  defp write_files(dir, files) do
    for {rel, bytes} <- files do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, bytes)
    end
  end

  defp list_files(dir) do
    [dir, "**"]
    |> Path.join()
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(&File.regular?/1)
    |> Enum.map(&Path.relative_to(&1, dir))
  end

  defp jsonl(rows), do: Enum.map_join(rows, &(Jason.encode!(&1) <> "\n"))
end
