defmodule FluencyLab.Repo.Migrations.CreateSettings do
  @moduledoc """
  Os valores configuráveis, com histórico (docs/08, "Configuração de regras de negócio").

  A primeira versão nasce aqui, na mesma transação da tabela: toda migração roda uma vez só, e
  nenhum caminho (app, release, testes) enxerga a tabela vazia. Os valores ficam escritos por
  extenso, e não vêm do código do app, para esta migração nunca mudar de sentido.

    * `points_*`: docs/03, "Pontuação de cada tentativa e intervalos"; docs/07, itens 21 e 59;
    * `repeat_requests`: docs/03, "Ouvinte exigente" (até 3 vezes, configurável); docs/07, item 49;
    * `chunk_hint_words`: docs/03, "Fluxo de correção" (o padrão é 2, por estimativa do Claude).
  """
  use Ecto.Migration

  @first_values ~s({"points_correct":100,"points_self_corrected":50,"points_wrong":0,) <>
                  ~s("repeat_requests":3,"chunk_hint_words":2})

  def up do
    create table(:settings_versions, options: "STRICT") do
      add :values, :map,
        null: false,
        check: %{name: "settings_versions_values_is_json", expr: ~s|json_valid("values")|}

      timestamps(type: :utc_datetime, updated_at: false)
    end

    execute """
    INSERT INTO settings_versions ("values", inserted_at)
    VALUES ('#{@first_values}', strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
    """

    # A tentativa aponta a versão que valia: uma versão nunca muda nem some.
    for operation <- ["UPDATE", "DELETE"] do
      execute """
      CREATE TRIGGER settings_versions_no_#{String.downcase(operation)}
      BEFORE #{operation} ON settings_versions
      BEGIN
        SELECT RAISE(ABORT, 'settings_versions: #{operation} proibido, o histórico não muda');
      END
      """
    end
  end

  def down do
    drop table(:settings_versions)
  end
end
