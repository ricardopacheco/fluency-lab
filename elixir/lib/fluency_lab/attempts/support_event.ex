defmodule FluencyLab.Attempts.SupportEvent do
  @moduledoc """
  Um apoio usado na tela, ligado à tentativa cujo feedback o mostrou (docs/03, "Estatísticas"). Vem
  depois de gravada a tentativa e nunca a altera. Abrir duas vezes gera duas linhas, menos o botão PT,
  que conta uma vez por tentativa (um índice único parcial garante).
  """
  use Ecto.Schema

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content.Card

  @kinds [:hint_shown, :examples_seen, :card_opened, :pt_opened]

  schema "attempt_support_events" do
    belongs_to :attempt, Attempt
    field :kind, Ecto.Enum, values: @kinds

    belongs_to :card, Card,
      foreign_key: :card_contraction,
      references: :contraction,
      type: :string

    field :occurred_at, :utc_datetime_usec
  end

  @type kind :: :hint_shown | :examples_seen | :card_opened | :pt_opened
  @type t :: %__MODULE__{}

  @doc "Os tipos de apoio que ficam nesta tabela."
  def kinds, do: @kinds
end
