defmodule FluencyLab.Repo.Migrations.SpeechModelsAndRecordings do
  @moduledoc """
  A voz na tentativa (docs/07, item 62): os modelos de transcrição numa tabela, os tempos de cada palavra das
  duas transcrições e a ligação com a gravação, que fica em arquivo (`FluencyLab.Recordings`).

    * **`speech_models`:** um modelo como ele rodou: a origem, o nome, a resolução dos tempos e os hashes da
      configuração e do código do motor (`data/contracts/speech/v1.json`). É a "versão do modelo de
      transcrição" de docs/03, "Estatísticas". A tentativa aponta dois, o de exibição e o de prova. A linha
      nunca muda nem some, como a do `Settings`, e duas linhas nunca têm a mesma identidade.
    * **`display_words` e `proof_words`:** as palavras de cada transcrição, com o início e o fim em ms, como
      o serviço as devolve. As pausas se calculam na leitura. Vazias (`NULL`) na tentativa digitada, que não
      tem tempos; `[]` é a transcrição vazia, que tem.
    * **`audio_sha256`, `audio_samples_sha256` e `audio_duration_ms`:** a gravação da tentativa, pelo hash
      do FLAC guardado, pelo hash das amostras (o mesmo áudio, seja qual for a compressão) e pela duração.
      O áudio fica em arquivo, nunca no banco.
    * **`speech_model` sai:** era o nome dos dois modelos num texto, a solução provisória da fatia 1. As
      tentativas que já existem passam a apontar o modelo daquele nome, sem tempos nem hashes, porque foram
      digitadas.

  As colunas entram por `ADD COLUMN`, como docs/08 prevê para as medidas novas, e a única linha antiga que
  muda é a das tentativas, que ganha a referência ao modelo que o texto já dizia. Para isso, o gatilho de
  `UPDATE` sai e volta dentro desta migração, que roda numa transação: se algo falha, nada fica.

  Só as tentativas digitadas existem antes desta migração (o banco de desenvolvimento; a release não tinha
  transcrição). Uma de outra origem, ou com dois modelos, não tem como ganhar tempos e hashes: a migração
  recusa e não muda nada.
  """
  use Ecto.Migration

  @identity ~w(origin name time_step_ms config_sha256 speech_code_sha256)

  def up do
    refuse_unknown_history()

    create table(:speech_models, options: "STRICT") do
      add :origin, :string,
        null: false,
        check: %{name: "speech_models_origin_known", expr: "origin IN ('fake', 'local')"}

      add :name, :string,
        null: false,
        check: %{name: "speech_models_name_not_empty", expr: "name <> ''"}

      add :time_step_ms, :integer,
        check: %{
          name: "speech_models_time_step_positive",
          expr: "time_step_ms IS NULL OR time_step_ms > 0"
        }

      add :config_sha256, :string,
        check: %{
          name: "speech_models_config_sha256_format",
          expr: sha256_or_null("config_sha256")
        }

      # O modelo do serviço tem resolução e os dois hashes; o do texto digitado, nenhum. O local sempre
      # vem do serviço.
      add :speech_code_sha256, :string,
        check: %{
          name: "speech_models_measured_together",
          expr: """
          #{sha256_or_null("speech_code_sha256")}
          AND (time_step_ms IS NULL) = (config_sha256 IS NULL)
          AND (config_sha256 IS NULL) = (speech_code_sha256 IS NULL)
          AND (origin = 'fake' OR time_step_ms IS NOT NULL)
          """
        }
    end

    # Os NULL contam como iguais: o modelo digitado é um só.
    execute """
    CREATE UNIQUE INDEX speech_models_identity_index ON speech_models (
      origin, name, coalesce(time_step_ms, 0), coalesce(config_sha256, ''),
      coalesce(speech_code_sha256, '')
    )
    """

    alter table(:attempts) do
      add :display_model_id, references(:speech_models)
      add :proof_model_id, references(:speech_models)

      add :display_words, {:array, :map},
        check: %{
          name: "attempts_display_words_is_array",
          expr: json_array_or_null("display_words")
        }

      add :proof_words, {:array, :map},
        check: %{name: "attempts_proof_words_is_array", expr: json_array_or_null("proof_words")}

      add :audio_duration_ms, :integer,
        check: %{
          name: "attempts_audio_duration_not_negative",
          expr: "audio_duration_ms IS NULL OR audio_duration_ms >= 0"
        }

      add :audio_samples_sha256, :string,
        check: %{
          name: "attempts_audio_samples_sha256_format",
          expr: sha256_or_null("audio_samples_sha256")
        }

      # A gravação vem inteira, com as palavras das duas transcrições, ou não vem. Sem ela, só a digitada.
      add :audio_sha256, :string,
        check: %{
          name: "attempts_recording_is_coherent",
          expr: """
          (audio_sha256 IS NULL AND audio_duration_ms IS NULL AND audio_samples_sha256 IS NULL
            AND display_words IS NULL AND proof_words IS NULL AND speech_origin = 'fake')
          OR (#{sha256("audio_sha256")} AND audio_duration_ms IS NOT NULL
            AND audio_samples_sha256 IS NOT NULL AND display_words IS NOT NULL
            AND proof_words IS NOT NULL)
          """
        }
    end

    # O que `speech_model` dizia vira a referência. Só existem tentativas digitadas (veja o módulo).
    execute """
    INSERT INTO speech_models (origin, name)
    SELECT DISTINCT speech_origin, speech_model FROM attempts ORDER BY 1, 2
    """

    execute "DROP TRIGGER attempts_no_update"

    execute """
    UPDATE attempts SET
      display_model_id = (SELECT m.id FROM speech_models AS m
        WHERE m.origin = attempts.speech_origin AND m.name = attempts.speech_model),
      proof_model_id = (SELECT m.id FROM speech_models AS m
        WHERE m.origin = attempts.speech_origin AND m.name = attempts.speech_model)
    """

    # O mesmo texto da migração das tentativas.
    forbid("attempts", "UPDATE")

    alter table(:attempts) do
      remove :speech_model
    end

    # A coluna nova não pode ser NOT NULL por `ADD COLUMN` com chave estrangeira. O gatilho faz esse papel,
    # e ainda amarra o modelo à origem da tentativa: um `NULL` ou um modelo que não existe também caem aqui.
    execute """
    CREATE TRIGGER attempts_models_follow_origin
    BEFORE INSERT ON attempts
    WHEN (SELECT origin FROM speech_models WHERE id = NEW.display_model_id) IS NOT NEW.speech_origin
      OR (SELECT origin FROM speech_models WHERE id = NEW.proof_model_id) IS NOT NEW.speech_origin
    BEGIN
      SELECT RAISE(ABORT, 'attempts: os dois modelos precisam existir e ser da origem da tentativa');
    END
    """

    # Tem tempos a transcrição feita por um modelo com resolução; a digitada não tem.
    execute """
    CREATE TRIGGER attempts_words_follow_models
    BEFORE INSERT ON attempts
    WHEN (NEW.display_words IS NULL)
        <> (SELECT time_step_ms IS NULL FROM speech_models WHERE id = NEW.display_model_id)
      OR (NEW.proof_words IS NULL)
        <> (SELECT time_step_ms IS NULL FROM speech_models WHERE id = NEW.proof_model_id)
    BEGIN
      SELECT RAISE(ABORT, 'attempts: os tempos das palavras não seguem o modelo da transcrição');
    END
    """

    # A tentativa aponta o modelo que valia: a linha nunca muda nem some, nem por REPLACE
    # (veja *_protect_history.exs).
    forbid("speech_models", "UPDATE")
    forbid("speech_models", "DELETE")

    same_identity = Enum.map_join(@identity, " AND ", &"old.#{&1} IS NEW.#{&1}")

    execute """
    CREATE TRIGGER speech_models_no_replace
    BEFORE INSERT ON speech_models
    WHEN EXISTS (SELECT 1 FROM speech_models AS old WHERE old.id = NEW.id)
      OR EXISTS (SELECT 1 FROM speech_models AS old WHERE #{same_identity})
    BEGIN
      SELECT RAISE(ABORT, 'speech_models: a linha já existe, e o histórico não é substituído');
    END
    """
  end

  # Voltar tiraria os tempos das palavras e a ligação de cada tentativa com a gravação, que nunca se perdem.
  # Como na migração das tentativas, o esquema muda numa migração nova, para a frente.
  def down do
    raise Ecto.MigrationError,
      message:
        "a migração dos modelos e das gravações não volta: o down apagaria os tempos das palavras e " <>
          "a ligação com as gravações. Mude o esquema numa migração nova"
  end

  defp refuse_unknown_history do
    %{rows: [[unknown]]} =
      repo().query!(
        "SELECT count(*) FROM attempts WHERE speech_origin <> 'fake' OR instr(speech_model, '+') > 0",
        [],
        log: false
      )

    if unknown > 0 do
      raise Ecto.MigrationError,
        message:
          "#{unknown} tentativa(s) de voz ou com dois modelos em speech_model: só as digitadas " <>
            "passam para a tabela dos modelos sem tempos nem hashes. Nada foi mudado"
    end
  end

  defp sha256(column), do: "(length(#{column}) = 64 AND #{column} NOT GLOB '*[^0-9a-f]*')"
  defp sha256_or_null(column), do: "(#{column} IS NULL OR #{sha256(column)})"

  defp json_array_or_null(column),
    do: "#{column} IS NULL OR (json_valid(#{column}) AND json_type(#{column}) = 'array')"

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
