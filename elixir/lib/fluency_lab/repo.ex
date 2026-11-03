defmodule FluencyLab.Repo do
  use Ecto.Repo,
    otp_app: :fluency_lab,
    adapter: Ecto.Adapters.SQLite3

  @doc """
  Roda `fun` e troca uma recusa do banco por `{:error, {:database, mensagem}}`: um gatilho, uma
  restrição, o banco ocupado ou a conexão perdida. A mensagem é a do SQLite ou a do Ecto, que citam a
  tabela e a restrição, e nunca os valores. Qualquer outra exceção segue adiante.
  """
  @spec guard((-> result)) :: result | {:error, {:database, String.t()}} when result: term()
  def guard(fun) do
    fun.()
  rescue
    error in [Exqlite.Error, Ecto.ConstraintError, DBConnection.ConnectionError] ->
      {:error, {:database, Exception.message(error)}}
  end
end
