defmodule FluencyLab.Recordings do
  @moduledoc """
  As gravações das tentativas no S3 local (docs/08, "A voz na tentativa"; docs/07, item 62): a chave, o
  envio na transação da tentativa, o apagar protegido e a escolha da sobra. O banco guarda só o hash, a
  duração e o hash das amostras (`FluencyLab.Attempts.Attempt`); o FLAC fica no bucket do banco
  (`FluencyLab.Storage`).

  ## A chave

  `attempts/<ano-mês>/<item>/<tentativa>.flac`, como `attempts/2026-11/W01-001/123.flac`, com o mês de
  `practiced_on`, o dia de estudo, que nunca é recalculado. Uma chave fora desse padrão nunca é apagada.

  ## Ou o áudio vem correto, ou nada fica

  Quem conduz é o `FluencyLab.Drills`, numa transação com a vaga de escrita pedida no começo: a tentativa é
  inserida, o objeto sobe por `upload/2` e só então vem o commit. Se o envio falha, a transação se desfaz, e
  `after_rollback/1` decide o que fazer com o objeto:

    * o S3 respondeu com erro, ou nada saiu: não há o que apagar;
    * a falha é ambígua, como o tempo esgotado ou a conexão caída: o objeto pode ter ficado, e sai pelo
      apagar protegido (`forget/1`).

  Se o commit falha depois de um envio bom, nada se apaga aqui: o objeto fica para a limpeza da subida
  (`FluencyLab.Recordings.Startup`), porque num erro de disco a tentativa pode reaparecer quando o banco abre
  de novo, e um apagar imediato a deixaria sem áudio.

  ## Quem é dono de um objeto

  A tentativa com áudio do número da chave, do mesmo item e do mesmo ano-mês. O SQLite dá o mesmo número a
  uma tentativa depois de uma inserção desfeita (o `AUTOINCREMENT` também volta no rollback), então o número
  sozinho não basta. No lugar de uma tentativa, vale o banco: o envio sobrescreve o que estiver ali.

  O apagar protegido pede a vaga de escrita do banco (`BEGIN IMMEDIATE`), confere de novo que nenhuma
  tentativa reclama a chave e só então apaga. Um envio em andamento segura a mesma vaga, então nunca se apaga
  o objeto de uma tentativa prestes a ser gravada.

  O FLAC é a voz (regra 1): nada daqui o põe num log, num erro ou num `inspect`.
  """

  import Ecto.Query

  require Logger

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Audio
  alias FluencyLab.Repo
  alias FluencyLab.Storage

  @prefix "attempts/"
  # `\z`, e não `$`, que aceitaria uma quebra de linha no fim. O número vai até 18 dígitos, que cabem num
  # inteiro do SQLite: uma chave com mais é de fora do padrão, e a consulta das donas não a recebe.
  @key ~r/^attempts\/(\d{4}-\d{2})\/([A-Za-z0-9][A-Za-z0-9_-]*)\/([1-9]\d{0,17})\.flac\z/
  @item_segment ~r/^[A-Za-z0-9][A-Za-z0-9_-]*\z/

  @type key :: String.t()
  @type owner :: %{id: pos_integer(), item_id: String.t(), practiced_on: Date.t()}

  @doc "O começo de toda chave de gravação: `attempts/`."
  def prefix, do: @prefix

  @doc """
  A chave da gravação da tentativa: `{:ok, "attempts/2026-11/W01-001/123.flac"}`, ou
  `{:error, :unsafe_item_id}` se o item não serve de segmento da chave.
  """
  @spec key(Attempt.t()) :: {:ok, key()} | {:error, :unsafe_item_id}
  def key(%Attempt{id: id, item_id: item_id, practiced_on: day}) do
    if Regex.match?(@item_segment, item_id),
      do: {:ok, "#{@prefix}#{month(day)}/#{item_id}/#{id}.flac"},
      else: {:error, :unsafe_item_id}
  end

  @doc "As partes de uma chave do padrão, `{:ok, %{month, item_id, id}}`, ou `:error` para outra."
  @spec parse_key(String.t()) ::
          {:ok, %{month: String.t(), item_id: String.t(), id: pos_integer()}} | :error
  def parse_key(key) do
    case Regex.run(@key, key, capture: :all_but_first) do
      [month, item_id, id] -> {:ok, %{month: month, item_id: item_id, id: String.to_integer(id)}}
      nil -> :error
    end
  end

  @doc """
  Envia a gravação da tentativa, que acabou de ser inserida, para a chave dela, como o último passo antes do
  commit. Devolve `:ok`, `{:error, :unsafe_item_id}` ou `{:error, {:storage, motivo, chave}}`, com o erro do
  `FluencyLab.Storage`, para `after_rollback/1`.
  """
  @spec upload(Attempt.t(), Audio.t()) ::
          :ok | {:error, :unsafe_item_id | {:storage, Storage.error(), key()}}
  def upload(%Attempt{} = attempt, %Audio{flac: flac}) do
    with {:ok, key} <- key(attempt) do
      case Storage.put(key, flac) do
        :ok -> :ok
        {:error, reason} -> {:error, {:storage, reason, key}}
      end
    end
  end

  @doc """
  Depois de desfazer a transação de um envio que falhou: se o objeto pode ter ficado, ele sai pelo apagar
  protegido (veja o módulo). Uma falha ao apagar só vai para o log, e a limpeza da próxima subida o tira.
  """
  @spec after_rollback(term()) :: :ok
  def after_rollback({:storage, reason, key}) do
    with true <- ambiguous?(reason),
         {:error, why} <- forget(key) do
      Logger.warning(
        "recordings: an upload to #{key} failed midway, and the object may stay " <>
          "(#{inspect(why)}); the next start removes it"
      )
    end

    :ok
  end

  def after_rollback(_reason), do: :ok

  # O S3 respondeu com erro, ou nada saiu: o objeto não ficou. O resto pode ter deixado o objeto.
  defp ambiguous?({:status, _status}), do: false
  defp ambiguous?(:not_configured), do: false
  defp ambiguous?(_reason), do: true

  @doc """
  O apagar protegido (veja o módulo): `{:ok, :deleted}`, `{:ok, :kept}` se alguma tentativa reclama a chave
  ou se ela está fora do padrão, ou `{:error, motivo}`, com o erro do `FluencyLab.Storage` ou do banco.
  """
  @spec forget(key()) :: {:ok, :deleted | :kept} | {:error, term()}
  def forget(key) do
    Repo.guard(fn ->
      Repo.transaction(
        fn ->
          with {:ok, %{id: id}} <- parse_key(key),
               %{leftover: [^key]} <- classify([key], owners([id])),
               :ok <- Storage.delete(key) do
            :deleted
          else
            {:error, reason} -> Repo.rollback(reason)
            _owned_or_foreign -> :kept
          end
        end,
        mode: :immediate
      )
    end)
  end

  @doc "Dos números `ids`, as tentativas com áudio, com o item e o dia de estudo: as donas possíveis."
  @spec owners([pos_integer()]) :: [owner()]
  def owners(ids) do
    Repo.all(
      from a in Attempt,
        where: a.id in ^ids and not is_nil(a.audio_sha256),
        select: %{id: a.id, item_id: a.item_id, practiced_on: a.practiced_on}
    )
  end

  @doc """
  Separa as chaves de uma página da listagem, sem S3 nem banco: `owned`, as que têm dona em `owners`;
  `leftover`, as do padrão sem dona, que são sobra; e `foreign`, as fora do padrão, que nunca se apagam.
  """
  @spec classify([key()], [owner()]) :: %{owned: [key()], leftover: [key()], foreign: [key()]}
  def classify(keys, owners) do
    by_id = Map.new(owners, &{&1.id, &1})

    groups =
      Enum.group_by(keys, fn key ->
        case parse_key(key) do
          {:ok, %{id: id, item_id: item_id, month: month}} ->
            case by_id[id] do
              %{item_id: ^item_id, practiced_on: day} ->
                if month(day) == month, do: :owned, else: :leftover

              _none ->
                :leftover
            end

          :error ->
            :foreign
        end
      end)

    Map.merge(%{owned: [], leftover: [], foreign: []}, groups)
  end

  defp month(%Date{} = day), do: Calendar.strftime(day, "%Y-%m")
end
