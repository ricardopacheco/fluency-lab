defmodule FluencyLab.Repo.Migrations.CreateContent do
  @moduledoc """
  O conteúdo carregado do pacote (docs/03, "Regras da carga"). O esquema está explicado em docs/08,
  "Esquema do conteúdo e do `Settings`".
  """
  use Ecto.Migration

  def up do
    create table(:content_loads, options: "STRICT") do
      add :version, :string, null: false
      add :git_commit, :string, null: false
      add :pack_created_at, :utc_datetime, null: false
      add :content_sha256, :string, null: false
      add :judge_code_sha256, :string, null: false
      add :item_count, :integer, null: false
      add :rule_count, :integer, null: false
      add :card_count, :integer, null: false
      add :linter_count, :integer, null: false
      add :contractions_key_pt, {:array, :string}, null: false
      add :contractions_key_en, {:array, :string}
      add :changes, :map, null: false
      add :loaded_at, :utc_datetime, null: false
    end

    # O caminho até a versão atual é circular: o item aponta para a versão, e a versão, para o item.
    # Por isso current_version_id aceita NULL, mas só dentro da transação da carga.
    create table(:content_items, primary_key: false, options: "STRICT") do
      add :id, :string, primary_key: true
      add :type, :string, null: false
      add :current_version_id, references(:content_item_versions)
      add :retired_load_id, references(:content_loads)
    end

    create table(:content_item_versions, options: "STRICT") do
      add :item_id, references(:content_items, type: :string), null: false
      add :number, :integer, null: false
      add :content_load_id, references(:content_loads), null: false
      add :theme, :string, null: false
      add :cefr, :string, null: false
      add :ai_generated, :boolean, null: false
      add :prompt, :map, null: false
      add :accepted, {:array, :string}
      add :frames, {:array, :string}
      add :model_answer, :string
      add :structure, {:array, :string}
      add :examples, {:array, :string}
      add :linters_off, {:array, :string}
      add :rule_ids, {:array, :string}, null: false
      add :registers, :map, null: false
      add :notes, :map, null: false

      add :source, :map,
        null: false,
        check: %{
          name: "content_item_versions_source_has_license",
          expr: "json_extract(source, '$.license') IS NOT NULL"
        }
    end

    create unique_index(:content_item_versions, [:item_id, :number])

    create table(:content_rules, primary_key: false, options: "STRICT") do
      add :id, :string, primary_key: true
      add :category, :string, null: false
      add :title, :string, null: false
      add :cefr, :string, null: false
      add :week, :integer
      add :rule_en, :string, null: false
      add :rule_pt, :string, null: false
      add :reminder, :string, null: false
      add :examples, {:array, :string}, null: false
      add :wrong, {:array, :map}, null: false
      add :sources, {:array, :string}, null: false
      add :notes, :string
      add :retired_load_id, references(:content_loads)
    end

    create table(:content_cards, primary_key: false, options: "STRICT") do
      add :contraction, :string, primary_key: true
      add :group, :string, null: false
      add :register, :string, null: false
      add :written, :boolean, null: false
      add :full, {:array, :string}, null: false
      add :ipa_us, {:array, :string}, null: false
      add :ipa_uk, {:array, :string}, null: false
      add :sounds_like, :string, null: false
      add :sounds_like_uk, :string
      add :warnings_en, {:array, :string}, null: false
      add :warnings_pt, {:array, :string}, null: false
      add :examples, {:array, :string}, null: false
      add :wrong, {:array, :map}, null: false
      add :rule_ids, {:array, :string}, null: false
      add :retired_load_id, references(:content_loads)
    end

    # O histórico não depende só do código: nem um UPDATE à mão consegue reescrevê-lo.
    for table <- ~w(content_loads content_item_versions) do
      forbid(table, "UPDATE")
      forbid(table, "DELETE")
    end

    for table <- ~w(content_items content_rules content_cards) do
      forbid(table, "DELETE")
    end
  end

  def down do
    # Com foreign_keys ligado, o DROP faz um DELETE implícito (sem disparar gatilhos) e recusa uma
    # linha que ainda seja apontada. Por isso solta o ciclo antes, e derruba as tabelas filhas primeiro.
    execute "UPDATE content_items SET current_version_id = NULL"

    drop table(:content_cards)
    drop table(:content_rules)
    drop table(:content_item_versions)
    drop table(:content_items)
    drop table(:content_loads)
  end

  defp forbid(table, operation) do
    execute """
    CREATE TRIGGER #{table}_no_#{String.downcase(operation)}
    BEFORE #{operation} ON #{table}
    BEGIN
      SELECT RAISE(ABORT, '#{table}: #{operation} proibido, o histórico não muda');
    END
    """
  end
end
