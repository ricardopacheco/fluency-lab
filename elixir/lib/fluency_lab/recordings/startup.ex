defmodule FluencyLab.Recordings.Startup do
  @moduledoc """
  O bucket das gravações na subida do app, antes de a tela aceitar um envio (docs/08, "A voz na tentativa").
  Fica entre as migrações e a tela, na árvore de supervisão, e termina na hora, sem processo. Só roda com o
  S3 de verdade (`FluencyLab.Storage.S3`), que entra com a voz: sem `SPEECH_URL`, nada disso roda, e o S3
  não é exigido.

    1. **O nome do bucket:** um nome que o S3 não aceita impede a subida.
    2. **O bucket:** sem ele, e sem tentativa com áudio no banco, o app o cria, e o 409 de um bucket que já
       existe conta como sucesso. Com tentativas com áudio, não cria: o erro vai para o log, e os envios
       falham. Um bucket vazio criado em silêncio esconderia uma restauração incompleta.
    3. **A limpeza da sobra:** lista `attempts/` página a página, confere cada página com o banco
       (`FluencyLab.Recordings.classify/2`) e apaga a sobra pelo apagar protegido
       (`FluencyLab.Recordings.forget/1`). Uma chave fora do padrão só é contada. Com mais de 10 sobras, não
       apaga nenhuma e registra no log: cada queda deixa no máximo uma, então muitas indicam banco e bucket
       de momentos diferentes (estimativa do agente de banco).

  **O tempo:** 30 s para tudo (estimativa do agente de banco). Depois de um reboot, o Docker sobe os
  contêineres pela política de `restart`, sem esperar o `depends_on`, e o app pode subir antes do S3. Por
  isso, enquanto o S3 não responde, cada passo tenta de novo a cada 1 s (estimativa do agente de Elixir: a
  conexão recusada volta na hora, e 1 s dá umas 30 tentativas sem pesar em nada enquanto o VersityGW sobe).
  Esgotado o tempo, ou numa falha, o erro vai para o log, e a subida continua; a próxima tenta de novo.
  """

  import Ecto.Query

  require Logger

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Recordings
  alias FluencyLab.Repo
  alias FluencyLab.Storage

  @budget_ms 30_000
  @retry_ms 1_000
  @max_leftovers 10

  @doc false
  def child_spec(opts) do
    %{id: __MODULE__, start: {__MODULE__, :start_link, [opts]}, restart: :temporary}
  end

  @doc false
  def start_link(_opts) do
    if Storage.impl() == Storage.S3, do: run()
    :ignore
  end

  @doc """
  Os três passos do módulo, num processo à parte, com o tempo total. Levanta `RuntimeError` se o nome do
  bucket não serve ao S3. Devolve `{:ok, relatório}` ou `{:error, motivo}`, já registrados no log. Opções,
  para os testes: `budget_ms:` e `retry_ms:`.
  """
  @spec run(keyword()) :: {:ok, map()} | {:error, term()}
  def run(opts \\ []) do
    bucket = Storage.bucket()

    unless Storage.valid_bucket?(bucket) do
      raise "the S3 bucket name #{inspect(bucket)}, from the database file name, is not valid for S3: " <>
              "use lowercase letters, digits and hyphens in the file name of DATABASE_PATH"
    end

    budget = Keyword.get(opts, :budget_ms, @budget_ms)
    retry = Keyword.get(opts, :retry_ms, @retry_ms)
    deadline = System.monotonic_time(:millisecond) + budget

    task =
      Task.Supervisor.async_nolink(FluencyLab.TaskSupervisor, fn -> prepare(deadline, retry) end)

    result =
      case Task.yield(task, budget) || Task.shutdown(task, :brutal_kill) do
        {:ok, result} -> result
        {:exit, _reason} -> {:error, :crashed}
        nil -> {:error, :timeout}
      end

    log(result, bucket)
    result
  end

  defp prepare(deadline, retry) do
    with {:ok, bucket} <- ensure_bucket(deadline, retry),
         {:ok, found} <- scan(nil, %{foreign: 0, leftover: []}, deadline, retry) do
      leftover = found.leftover
      report = %{bucket: bucket, foreign: found.foreign, leftover: length(leftover)}

      if length(leftover) > @max_leftovers do
        {:ok, Map.put(report, :refused, true)}
      else
        {:ok, Map.merge(report, forget_all(leftover, deadline, retry))}
      end
    end
  end

  defp ensure_bucket(deadline, retry) do
    case retrying(&Storage.head_bucket/0, deadline, retry) do
      :ok ->
        {:ok, :exists}

      {:error, {:status, 404}} ->
        if Repo.exists?(from a in Attempt, where: not is_nil(a.audio_sha256)) do
          {:error, :bucket_missing}
        else
          case retrying(&Storage.create_bucket/0, deadline, retry) do
            :ok -> {:ok, :created}
            {:error, {:status, 409}} -> {:ok, :exists}
            {:error, reason} -> {:error, {:create_bucket, reason}}
          end
        end

      {:error, reason} ->
        {:error, {:head_bucket, reason}}
    end
  end

  # A listagem inteira, uma página por vez, cada uma conferida com o banco numa consulta.
  defp scan(continuation, found, deadline, retry) do
    case retrying(fn -> Storage.list(Recordings.prefix(), continuation) end, deadline, retry) do
      {:ok, %{keys: keys, next: next}} ->
        ids = for key <- keys, {:ok, %{id: id}} <- [Recordings.parse_key(key)], do: id
        page = Recordings.classify(keys, Recordings.owners(ids))

        found = %{
          foreign: found.foreign + length(page.foreign),
          leftover: found.leftover ++ page.leftover
        }

        if next, do: scan(next, found, deadline, retry), else: {:ok, found}

      {:error, reason} ->
        {:error, {:list, reason}}
    end
  end

  defp forget_all(keys, deadline, retry) do
    Enum.reduce(keys, %{deleted: 0, kept: 0, failed: 0}, fn key, counts ->
      case retrying(fn -> Recordings.forget(key) end, deadline, retry) do
        {:ok, outcome} -> Map.update!(counts, outcome, &(&1 + 1))
        {:error, _reason} -> Map.update!(counts, :failed, &(&1 + 1))
      end
    end)
  end

  # Tenta de novo enquanto o S3 não responde, se couber no tempo total.
  defp retrying(fun, deadline, retry) do
    with {:error, {:unavailable, _reason}} = result <- fun.() do
      if System.monotonic_time(:millisecond) + retry < deadline do
        Process.sleep(retry)
        retrying(fun, deadline, retry)
      else
        result
      end
    end
  end

  defp log({:ok, %{refused: true} = report}, bucket) do
    Logger.error(
      "recordings: the bucket #{bucket} has #{report.leftover} objects without an attempt, more than " <>
        "#{@max_leftovers}, so none was removed: the database and the bucket may come from different " <>
        "moments"
    )
  end

  defp log({:ok, %{leftover: 0, foreign: 0}}, _bucket), do: :ok

  defp log({:ok, report}, bucket) do
    Logger.warning(
      "recordings: at start, the bucket #{bucket} had #{report.deleted} leftover object(s) removed, " <>
        "#{report.kept} kept, #{report.failed} left for the next start and #{report.foreign} " <>
        "unknown key(s) left alone"
    )
  end

  defp log({:error, :bucket_missing}, bucket) do
    Logger.error(
      "recordings: the bucket #{bucket} does not exist, and the database has attempts with audio, so it " <>
        "was not created: recordings can't be saved until the bucket is restored with the database"
    )
  end

  defp log({:error, reason}, bucket) do
    Logger.error(
      "recordings: the start check of the bucket #{bucket} failed (#{inspect(reason)}); " <>
        "the next start tries again"
    )
  end
end
