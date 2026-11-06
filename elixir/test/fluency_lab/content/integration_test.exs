defmodule FluencyLab.Content.IntegrationTest do
  @moduledoc """
  O pacote real (`CONTENT_PACK` ou `tmp/packs/current`) e o `Judge` real, em `JUDGE_URL`. Os números
  são os do pacote `2026.10.31-2` e os de docs/10: mudam com o material.
  """
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureIO
  import Mox

  alias FluencyLab.Content
  alias FluencyLab.Content.{Card, Command, Item, ItemVersion, Load, Pack, Rule}
  alias FluencyLab.Judge

  @moduletag :integration

  setup :verify_on_exit!

  setup do
    # O comando usa a implementação configurada; aqui, ela leva ao serviço de verdade.
    stub(Judge.Mock, :health, &Judge.HTTP.health/0)
    stub(Judge.Mock, :reload, fn -> flunk("o comando nunca recarrega o Judge sozinho") end)
    :ok
  end

  defp manifest do
    Content.pack_path() |> Path.join("manifest.json") |> File.read!() |> Jason.decode!()
  end

  test "carrega 100 itens, 135 regras, 70 fichas e 92 regras fixas" do
    assert {:ok, %{status: :loaded, load: load}} = Content.load_pack()

    assert load.item_count == 100
    assert load.rule_count == 135
    assert load.card_count == 70
    assert load.linter_count == 92

    assert length(Content.list_active_items()) == 100
    assert Repo.aggregate(Rule, :count) == 135
    assert length(Content.list_active_cards()) == 70
    assert Repo.aggregate(ItemVersion, :count) == 100
    assert Enum.all?(Content.list_active_items(), &(not Item.retired?(&1)))
  end

  test "os dois lados calculam o mesmo content_sha256" do
    manifest = manifest()

    # O valor do manifesto veio de fluency.content.make_pack, em Python.
    assert Pack.content_digest(manifest["files"]) == manifest["content_sha256"]
    assert {:ok, %{load: load}} = Content.load_pack()
    assert load.content_sha256 == manifest["content_sha256"]
    assert load.version == manifest["version"]
    assert load.git_commit == manifest["commit"]
  end

  test "a segunda carga não muda nada" do
    assert {:ok, %{status: :loaded, load: load}} = Content.load_pack()

    tables = fn ->
      for schema <- [Load, Item, ItemVersion, Rule, Card] do
        schema |> Repo.all() |> Enum.sort_by(&Ecto.primary_key(&1))
      end
    end

    before = tables.()

    assert {:ok, %{status: :unchanged, load: again}} = Content.load_pack()
    assert again.id == load.id
    assert tables.() == before
  end

  test "o texto do material chega ao banco como está no pacote, em todos os itens" do
    dir = Content.pack_path()
    assert {:ok, _} = Content.load_pack()

    rows =
      dir
      |> Path.join("content/packs/week-01/items.jsonl")
      |> File.stream!()
      |> Enum.map(&Jason.decode!/1)

    for row <- rows do
      item = Content.get_item(row["id"])
      version = item.current_version
      assert Atom.to_string(item.type) == row["type"]

      for field <-
            ~w(theme cefr ai_generated prompt accepted frames model_answer structure examples
                      linters_off rule_ids registers notes source)a do
        assert Map.fetch!(version, field) == row[Atom.to_string(field)],
               "#{row["id"]}.#{field} mudou"
      end

      assert ItemVersion.license(version) == row["source"]["license"]
    end
  end

  test "as regras e as fichas que o feedback usa estão lá" do
    assert {:ok, _} = Content.load_pack()

    assert Content.get_rule("R-PS-3S").reminder == "he/she/it → verb + s"
    assert Content.get_card("I'm").sounds_like == "Áim"
    assert Content.get_card("'cause").register == "informal"
    assert [_ | _] = Content.current_load().contractions_key_pt
  end

  test "o comando compara o pacote carregado com o do Judge real" do
    expected = manifest()["version"]

    output =
      capture_io(fn ->
        assert Command.load_and_report([]) == :ok
      end)

    assert output =~ "Pacote #{expected} carregado"
    assert output =~ "Judge: no mesmo pacote, #{expected}."
    assert {:ok, %{version: ^expected}} = Content.judge_status()
  end

  test "um veredito real do Judge vira tentativa, com o achado e os motivos" do
    alias FluencyLab.Attempts
    alias FluencyLab.Speech.{Transcript, Transcription}

    assert {:ok, %{load: load}} = Content.load_pack()
    id = "W01-001"
    answer = "She work at home."

    assert {:ok, verdict} = Judge.HTTP.judge(id, answer, Load.pack(load))

    assert {:ok, attempt} =
             Attempts.record_attempt(%{
               item_id: id,
               verdict: verdict,
               proof_verdict: verdict,
               transcription: %Transcription{
                 origin: :fake,
                 display: %Transcript{model: "fake", text: answer},
                 proof: %Transcript{model: "fake", text: answer}
               }
             })

    read = Repo.get!(Attempts.Attempt, attempt.id)

    assert read.result == verdict.result
    assert Enum.map(read.hits, & &1["rule_id"]) == Enum.map(verdict.hits, & &1.rule_id)
    assert read.review == verdict.review
    assert read.content_load_id == load.id
  end
end
