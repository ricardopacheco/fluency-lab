defmodule FluencyLab.Repo.Migrations.ProtectHistory do
  @moduledoc """
  Fecha o que os gatilhos das migrações anteriores deixavam passar (revisão de banco, 2026-11-03).

    * **`INSERT OR REPLACE` e `REPLACE`:** no conflito, o SQLite apaga a linha antiga sem disparar o
      gatilho de `DELETE`, a menos que `recursive_triggers` esteja ligado. Aqui, cada tabela protegida
      recusa um `INSERT` sobre uma linha que já existe, por qualquer chave única. O gatilho dispara antes
      do conflito, então também recusa `ON CONFLICT DO NOTHING` e `DO UPDATE`: a carga e as gravações
      usam só `INSERT` de linha nova e `UPDATE`. `recursive_triggers` fica ligado na conexão, em
      `config/config.exs`, como reforço.
    * **A identidade do conteúdo não muda:** o ID e o tipo do item, o ID da regra e a contração da
      ficha. A versão atual do item é sempre uma versão dele.
    * **O motivo de não contar segue o resultado** numa tentativa normal, como em
      `FluencyLab.Attempts.Outcome`.
    * **O botão PT conta uma vez por tentativa:** um índice único parcial.

  Nada aqui altera uma linha: os gatilhos só valem para o que for gravado depois, e o índice único
  falha, sem mudar nada, se o banco já tiver dois `pt_opened` na mesma tentativa.
  """
  use Ecto.Migration

  @pt_opened_index :attempt_support_events_pt_opened_once_index

  # Cada tabela protegida e as chaves únicas dela. `old` é a linha que já existe.
  @unique_keys [
    content_loads: ["old.id = NEW.id"],
    content_items: ["old.id = NEW.id"],
    content_item_versions: [
      "old.id = NEW.id",
      "old.item_id = NEW.item_id AND old.number = NEW.number"
    ],
    content_rules: ["old.id = NEW.id"],
    content_cards: ["old.contraction = NEW.contraction"],
    settings_versions: ["old.id = NEW.id"],
    attempts: ["old.id = NEW.id"],
    attempt_support_events: [
      "old.id = NEW.id",
      "NEW.kind = 'pt_opened' AND old.kind = 'pt_opened' AND old.attempt_id = NEW.attempt_id"
    ],
    item_discards: ["old.id = NEW.id"]
  ]

  @triggers Enum.map(@unique_keys, fn {table, _keys} -> "#{table}_no_replace" end) ++
              ~w(content_items_identity_fixed content_items_current_version_is_own_on_insert
                 content_items_current_version_is_own_on_update content_rules_id_fixed
                 content_cards_contraction_fixed attempts_reason_follows_result)

  def up do
    for {table, keys} <- @unique_keys do
      conflict =
        Enum.map_join(keys, "\n  OR ", &"EXISTS (SELECT 1 FROM #{table} AS old WHERE #{&1})")

      execute """
      CREATE TRIGGER #{table}_no_replace
      BEFORE INSERT ON #{table}
      WHEN #{conflict}
      BEGIN
        SELECT RAISE(ABORT, '#{table}: a linha já existe, e o histórico não é substituído');
      END
      """
    end

    # O tipo muda só com um ID novo (regra 5 da carga), e o ID nunca muda.
    execute """
    CREATE TRIGGER content_items_identity_fixed
    BEFORE UPDATE OF id, type ON content_items
    WHEN NEW.id IS NOT OLD.id OR NEW.type IS NOT OLD.type
    BEGIN
      SELECT RAISE(ABORT, 'content_items: o ID e o tipo não mudam');
    END
    """

    # NULL só existe dentro da transação da carga, antes da primeira versão (veja a migração do conteúdo).
    for {operation, suffix} <- [
          {"INSERT", "on_insert"},
          {"UPDATE OF current_version_id", "on_update"}
        ] do
      execute """
      CREATE TRIGGER content_items_current_version_is_own_#{suffix}
      BEFORE #{operation} ON content_items
      WHEN NEW.current_version_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM content_item_versions AS v
        WHERE v.id = NEW.current_version_id AND v.item_id = NEW.id
      )
      BEGIN
        SELECT RAISE(ABORT, 'content_items: a versão atual precisa ser deste item');
      END
      """
    end

    # O texto da regra e da ficha muda no lugar (docs/08, "Carga do pacote"); a chave, não.
    for {table, key, name} <- [
          {"content_rules", "id", "content_rules_id_fixed"},
          {"content_cards", "contraction", "content_cards_contraction_fixed"}
        ] do
      execute """
      CREATE TRIGGER #{name}
      BEFORE UPDATE OF #{key} ON #{table}
      WHEN NEW.#{key} IS NOT OLD.#{key}
      BEGIN
        SELECT RAISE(ABORT, '#{table}: #{key} não muda');
      END
      """
    end

    # A mesma tabela de FluencyLab.Attempts.Outcome. A repetição de treino e a do fim do dia aceitam
    # qualquer resultado, e a certa ou errada que conta, sem motivo, já é conferida pelos CHECK.
    execute """
    CREATE TRIGGER attempts_reason_follows_result
    BEFORE INSERT ON attempts
    WHEN NEW.kind = 'drill' AND NOT (CASE NEW.not_counted_reason
      WHEN 'not_recognized' THEN NEW.result = 'nao_reconhecido'
      WHEN 'repeat_request' THEN NEW.result = 'divergente'
      WHEN 'not_understood' THEN NEW.result = 'nao_entendido'
      WHEN 'internal_mark' THEN NEW.result IN ('nao_reconhecido', 'divergente')
      ELSE 1
    END)
    BEGIN
      SELECT RAISE(ABORT, 'attempts: o motivo de não contar não é o do resultado');
    END
    """

    create unique_index(:attempt_support_events, [:attempt_id],
             where: "kind = 'pt_opened'",
             name: @pt_opened_index
           )
  end

  # Só tira as proteções, sem apagar nenhuma linha. Voltar além daqui para na migração das tentativas.
  def down do
    drop index(:attempt_support_events, [:attempt_id], name: @pt_opened_index)

    for name <- @triggers, do: execute("DROP TRIGGER #{name}")
  end
end
