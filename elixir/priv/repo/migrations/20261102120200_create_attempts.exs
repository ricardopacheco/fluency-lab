defmodule FluencyLab.Repo.Migrations.CreateAttempts do
  @moduledoc """
  O histórico de aprendizagem (docs/03, "Estatísticas"). O esquema está explicado em docs/08,
  "Esquema das tentativas".

  Fluência, áudio e pronúncia não têm coluna: não existem nesta entrega e entram numa migração própria,
  com o valor vazio nas tentativas antigas, porque nelas a medida não foi feita.
  """
  use Ecto.Migration

  def up do
    create table(:attempts, options: "STRICT") do
      add :practiced_on, :date,
        null: false,
        check: %{
          name: "attempts_practiced_on_is_date",
          expr: "practiced_on IS date(practiced_on)"
        }

      add :attempted_at, :utc_datetime_usec, null: false

      add :item_id, references(:content_items, type: :string), null: false
      add :item_version_id, references(:content_item_versions), null: false
      add :content_load_id, references(:content_loads), null: false
      add :settings_version_id, references(:settings_versions), null: false

      add :drill_type, :string,
        null: false,
        check: one_of("attempts_drill_type_known", "drill_type", ~w(cue_pt transform frame chunk))

      add :speech_origin, :string,
        null: false,
        check: one_of("attempts_speech_origin_known", "speech_origin", ~w(fake local))

      add :speech_model, :string, null: false

      add :kind, :string,
        null: false,
        check: one_of("attempts_kind_known", "kind", ~w(drill training_repeat end_of_day))

      add :display_result, :string,
        null: false,
        check:
          one_of(
            "attempts_display_result_known",
            "display_result",
            ~w(certo errado nao_reconhecido)
          )

      add :proof_result, :string,
        null: false,
        check:
          one_of("attempts_proof_result_known", "proof_result", ~w(certo errado nao_reconhecido))

      # Vale o que as duas transcrições disseram, e a divergência fica à vista (docs/03, "Ouvinte exigente").
      add :result, :string,
        null: false,
        check: %{
          name: "attempts_result_follows_transcripts",
          expr: """
          (result = display_result AND result = proof_result)
          OR (result IN ('divergente', 'nao_entendido') AND display_result <> proof_result)
          """
        }

      add :hits, {:array, :map}, null: false
      add :proof_hits, {:array, :map}, null: false
      add :review, {:array, :string}, null: false

      add :self_corrected, :boolean, null: false

      # Só a tentativa normal, julgada certa ou errada, pode contar. Quem lê a nota usa `counted`, e estas
      # regras impedem que ele diga outra coisa que não o motivo e os pontos.
      add :counted, :boolean,
        null: false,
        check: %{
          name: "attempts_counted_is_coherent",
          expr: """
          counted = (not_counted_reason IS NULL)
          AND counted = (points IS NOT NULL)
          AND (counted = 0 OR (kind = 'drill' AND result IN ('certo', 'errado')))
          """
        }

      add :not_counted_reason, :string,
        check: %{
          name: "attempts_not_counted_reason_known",
          expr: """
          not_counted_reason IS NULL
          OR (kind <> 'drill' AND not_counted_reason = kind)
          OR (kind = 'drill' AND not_counted_reason IN
              ('not_recognized', 'repeat_request', 'not_understood', 'internal_mark'))
          """
        }

      add :points, :integer,
        check: %{name: "attempts_points_in_range", expr: "points BETWEEN 0 AND 100"}

      add :tries_to_correct, :integer,
        check: %{
          name: "attempts_tries_to_correct_only_on_correct",
          expr: """
          CASE WHEN counted = 1 AND result = 'certo'
            THEN coalesce(tries_to_correct, 0) >= 1
            ELSE tries_to_correct IS NULL
          END
          """
        }

      add :display_transcript, :text, null: false
      add :proof_transcript, :text, null: false
    end

    # A nota do dia e o que já contou olham um dia; a curva por item olha um item ao longo dos dias.
    create index(:attempts, [:practiced_on, :item_id])
    create index(:attempts, [:item_id, :practiced_on])

    # O que acontece na tela depois de gravada a tentativa: um acréscimo, que nunca altera a tentativa.
    create table(:attempt_support_events, options: "STRICT") do
      add :attempt_id, references(:attempts), null: false

      add :kind, :string,
        null: false,
        check:
          one_of(
            "attempt_support_events_kind_known",
            "kind",
            ~w(hint_shown examples_seen card_opened pt_opened)
          )

      add :card_contraction, references(:content_cards, column: :contraction, type: :string),
        check: %{
          name: "attempt_support_events_card_only_when_opened",
          expr: "(kind = 'card_opened') = (card_contraction IS NOT NULL)"
        }

      add :occurred_at, :utc_datetime_usec, null: false
    end

    create index(:attempt_support_events, [:attempt_id])

    # Só a contagem: o áudio descartado é apagado na hora, sem análise (docs/03, "Ouvinte exigente").
    create table(:item_discards, options: "STRICT") do
      add :item_id, references(:content_items, type: :string), null: false

      add :practiced_on, :date,
        null: false,
        check: %{
          name: "item_discards_practiced_on_is_date",
          expr: "practiced_on IS date(practiced_on)"
        }

      add :discarded_at, :utc_datetime_usec, null: false
    end

    create index(:item_discards, [:item_id, :practiced_on])

    # A versão precisa ser deste item, e o tipo, o dele. Nenhuma chave estrangeira diz isso sozinha.
    execute """
    CREATE TRIGGER attempts_version_belongs_to_item
    BEFORE INSERT ON attempts
    WHEN NOT EXISTS (
      SELECT 1
      FROM content_item_versions AS v
      JOIN content_items AS i ON i.id = v.item_id
      WHERE v.id = NEW.item_version_id AND i.id = NEW.item_id AND i.type = NEW.drill_type
    )
    BEGIN
      SELECT RAISE(ABORT, 'attempts: a versão ou o tipo não são os deste item');
    END
    """

    # Um banco só tem uma origem (docs/07, item 61): digitado em desenvolvimento, voz no de verdade.
    # Como vale desde a primeira linha, basta olhar a primeira: a conta não cresce com o histórico.
    execute """
    CREATE TRIGGER attempts_one_speech_origin
    BEFORE INSERT ON attempts
    WHEN (SELECT speech_origin FROM attempts ORDER BY id LIMIT 1) <> NEW.speech_origin
    BEGIN
      SELECT RAISE(ABORT, 'attempts: este banco guarda tentativas de outra origem de transcrição');
    END
    """

    for table <- ~w(attempts attempt_support_events item_discards) do
      forbid(table, "UPDATE")
      forbid(table, "DELETE")
    end
  end

  # Voltar esta migração apagaria o histórico de aprendizagem, que nunca se perde. Um banco de
  # desenvolvimento descartável recomeça apagando o arquivo, e uma mudança no esquema vem numa migração
  # nova, para a frente.
  def down do
    raise Ecto.MigrationError,
      message:
        "a migração das tentativas não volta: o down apagaria o histórico de aprendizagem. " <>
          "Mude o esquema numa migração nova"
  end

  defp one_of(name, column, values) do
    list = Enum.map_join(values, ", ", &"'#{&1}'")
    %{name: name, expr: "#{column} IN (#{list})"}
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
