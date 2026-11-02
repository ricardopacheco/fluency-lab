defmodule FluencyLab.Content.Row do
  @moduledoc false
  # O que as linhas do pacote têm em comum, para nada do pacote se perder ou mudar sem aviso.

  import Ecto.Changeset

  # Sem isto, o cast tira espaços e apaga strings vazias: o texto do material chega ao banco como está.
  def cast_exact(struct, row, fields) do
    cast(struct, row, fields,
      empty_values: [],
      message: fn _field, _meta -> "tem um valor inválido" end
    )
  end

  def require_fields(changeset, fields),
    do: validate_required(changeset, fields, message: "está faltando")

  def require_lists(changeset, fields) do
    Enum.reduce(fields, changeset, fn field, changeset ->
      validate_length(changeset, field, min: 1, message: "não pode ser vazio")
    end)
  end

  @doc "A struct da linha, ou os problemas: os dos campos e os campos que o app não saberia guardar."
  def finish(changeset, row, known_keys) do
    unknown = Map.keys(row) -- known_keys

    problems =
      Enum.map(unknown, &"campo desconhecido: #{&1}") ++
        Enum.map(changeset.errors, fn {field, {message, _}} -> "#{field} #{message}" end)

    if problems == [], do: {:ok, apply_changes(changeset)}, else: {:error, Enum.sort(problems)}
  end
end
