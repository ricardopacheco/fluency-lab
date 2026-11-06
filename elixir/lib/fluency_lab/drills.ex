defmodule FluencyLab.Drills do
  @moduledoc """
  Conduz o drill: a fila do dia, a pista, a transcrição, o julgamento, a dica, a nova tentativa e os bons
  exemplos (docs/08, "Contextos"). As decisões do fluxo ficam em `FluencyLab.Drills.Session`, que é pura.
  Aqui se lê o `Content` e o `Settings`, se chama o `Speech` e o `Judge`, e se grava pelo `Attempts`.

  Cada função que muda algo recebe a sessão e devolve a próxima. Num erro, a sessão continua sendo a
  que quem chama já tem: ela não anda, e repetir depois funciona.

  ## A resposta que não dá para conferir

  Se o `Judge` recusa uma transcrição por ser longa demais (`:answer_too_long`) ou por ter uma "palavra" que
  não é fala (`:answer_not_speech`), ela vira não reconhecida, com a marca `:too_long` ou `:not_speech` entre
  os motivos de revisão (`FluencyLab.Judge.Verdict.unchecked/2`; docs/03, "Gravação"). A troca é por
  transcrição: se só uma passou do limite, as duas divergem.

  ## Erros de `submit/3`

    * `{:judge, motivo}`: nada foi julgado nem gravado (docs/03, regra 8 da carga). `motivo` é o erro de
      `FluencyLab.Judge.judge/3`: `:no_pack`, `{:unavailable, _}`, `{:pack_mismatch, _}` e os demais, menos
      os dois acima. `:invalid_request` é defeito do pedido e deixa uma linha de log, sem o texto;
    * `{:speech, motivo}`: nada foi julgado nem gravado. Na release, sem `Speech` real, é `:not_configured`;
    * `{:pack_changed, %{session: versão, loaded: versão}}`: uma carga passou desde o começo da sessão,
      antes de julgar ou entre o julgamento e a gravação, e o que está na tela pode não ser mais o item.
      Nada foi gravado. Quem chama pede o próximo a `next_session/1`;
    * `{:stale_session, :day_changed | :item_changed}`: a sessão está desatualizada. O dia de estudo virou
      desde que ela abriu, ou outra tentativa do item entrou no dia, de outra aba ou de outro aparelho.
      Nada foi gravado, e quem chama pede o próximo a `next_session/1`, como em `:pack_changed`;
    * `{:record, motivo}`: nada ficou gravado. O `Attempts` recusou, com os erros de `record_attempt/2`,
      ou o envio da gravação ao S3 falhou, com `{:storage, motivo}` e o erro de `FluencyLab.Storage`;
    * `{:invalid_event, estado}`: a sessão não espera uma gravação neste estado.

  ## A gravação

  Com `{:audio, %Audio{}}`, a tentativa e o FLAC entram juntos, ou nenhum entra: o envio ao S3 é o último
  passo da transação da tentativa, antes do commit (`FluencyLab.Recordings`; docs/08, "A voz na tentativa").
  Ele segura a vaga de escrita do banco durante o envio, que tem 1,5 s no máximo. Quem chama da tela roda
  `submit/3` num processo à parte, para uma aba fechada no meio não interromper a transação.

  ## A fala do usuário

  Os erros só trazem átomos e versões, e a transcrição fica fora de log e `inspect`, como em
  `FluencyLab.Speech`, `FluencyLab.Attempts` e na `Session`.
  """

  alias FluencyLab.Attempts
  alias FluencyLab.Audio
  alias FluencyLab.Content
  alias FluencyLab.Content.{Card, Load}
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Verdict
  alias FluencyLab.Recordings
  alias FluencyLab.Repo
  alias FluencyLab.Settings
  alias FluencyLab.Speech
  alias FluencyLab.Speech.Transcription

  require Logger

  # A ordem da fila, a mesma do pacote (data/README.md, "items.jsonl").
  @types [:cue_pt, :transform, :frame, :chunk]

  @type submit_error ::
          {:judge, Judge.judge_error()}
          | {:speech, Speech.error()}
          | {:pack_changed, %{session: String.t(), loaded: String.t() | nil}}
          | {:stale_session, :day_changed | :item_changed}
          | {:record, Attempts.record_error() | term()}
          | {:invalid_event, Session.state()}

  @doc """
  A fila do dia: `items`, os IDs que faltam, em ordem; `done`, os itens já encerrados hoje; e `total`.
  Os 4 tipos ficam intercalados, e a ordem depende só dos itens ativos: o primeiro de cada tipo, depois o
  segundo de cada tipo, e assim por diante.

  Fica de fora o que já contou no dia e o que foi encerrado hoje sem tentativa contada, que só volta no
  dia seguinte (docs/07, item 61). A exceção é o item parado na dica depois de um primeiro erro
  (`Attempts.pending_hint/2`): ele não está encerrado e vem antes dos outros, para a sessão perdida
  voltar antes de um item novo (usuário, 2026-11-02). O dia sai de `Attempts.today/1`. Opção: `now:`,
  para testes.
  """
  @spec queue(keyword()) :: %{
          items: [String.t()],
          done: non_neg_integer(),
          total: non_neg_integer()
        }
  def queue(opts \\ []) do
    date = Attempts.today(opts)
    counted = Attempts.counted_item_ids(date)

    closed =
      for {item_id, not_counted} <- Attempts.not_counted_by_item(date),
          Session.closed_today?(not_counted),
          into: MapSet.new(),
          do: item_id

    active = interleave(Content.list_active_items())
    pending = Attempts.pending_hint_item_ids(date)
    {resumed, others} = Enum.split_with(active, &MapSet.member?(pending, &1.id))
    left = Enum.reject(others, &(MapSet.member?(counted, &1.id) or MapSet.member?(closed, &1.id)))

    %{
      items: Enum.map(resumed ++ left, & &1.id),
      done: length(others) - length(left),
      total: length(active)
    }
  end

  @doc """
  A sessão do próximo item da fila. A fila acabar é um estado: `:finished`. Sem pacote carregado,
  `{:error, :no_pack}`. Opção: `now:`, para testes.

  A fila e a abertura leem o mesmo instante do banco, então uma carga no meio não faz `start/2` recusar
  o item que a fila escolheu: não há `:unknown_item` nem `:retired_item` aqui.
  """
  @spec next_session(keyword()) :: {:ok, Session.t()} | :finished | {:error, :no_pack}
  def next_session(opts \\ []) do
    read(fn ->
      case {Content.current_load(), queue(opts).items} do
        {nil, _items} -> {:error, :no_pack}
        {_load, []} -> :finished
        {_load, [item_id | _]} -> start(item_id, opts)
      end
    end)
  end

  @doc """
  A sessão de um item, na pista ou, se ele parou na dica depois de um primeiro erro, de volta à dica, sem
  gravar nada. Devolve `{:ok, sessão}` ou o erro `:no_pack`, `:unknown_item` ou `:retired_item`.
  Opção: `now:`, para testes.

  A sessão guarda o pacote, o dia e a última tentativa do item nele, lidos no mesmo instante do banco que
  o resto, para `submit/3` reconhecer uma sessão desatualizada.
  """
  @spec start(String.t(), keyword()) ::
          {:ok, Session.t()} | {:error, :no_pack | :unknown_item | :retired_item}
  def start(item_id, opts \\ []) do
    read(fn ->
      with {:ok, load} <- Content.fetch_current_load(),
           {:ok, item} <- Content.fetch_active_item(item_id) do
        date = Attempts.today(opts)

        session =
          Session.new(item,
            values: Settings.current().values,
            pack: Load.pack(load),
            day: date,
            seen_attempt_id: Attempts.last_attempt_id(item_id, date),
            rules: read_rules(item.current_version.rule_ids),
            contractions: Enum.map(Content.list_active_cards(), & &1.contraction),
            history: Map.get(Attempts.not_counted_by_item(date), item_id, %{})
          )

        {:ok, resume_if_pending(session, Attempts.pending_hint(item_id, date))}
      end
    end)
  end

  # As leituras numa transação: no WAL do SQLite, ela vê o banco de um instante só, mesmo que uma carga
  # ou uma gravação termine no meio. Só lê, então não pede a vaga de escrita.
  defp read(fun) do
    {:ok, result} = Repo.transaction(fun)
    result
  end

  defp resume_if_pending(session, nil), do: session

  defp resume_if_pending(session, attempt) do
    Session.resume_hint(session, attempt, read_rules(Session.fired_rule_ids(attempt)))
  end

  @doc """
  O que esta instalação aceita como resposta: `:typed`, só com o `Speech` falso, `:audio`, com o cliente
  HTTP, que entra com `SPEECH_URL`, ou `:none`, na release sem `SPEECH_URL`. A tela não oferece o que não
  funcionaria (docs/07, itens 61 e 62).
  """
  @spec input_mode() :: Speech.input_mode()
  defdelegate input_mode(), to: Speech

  @doc """
  As respostas destacadas de outros itens do mesmo tema já praticados, os mais recentes primeiro, para a
  barra lateral (docs/07, item 58). Lê o que já existe, e nada aqui conta como apoio usado.
  """
  @spec practiced_in_theme(Session.t(), pos_integer()) :: [String.t()]
  def practiced_in_theme(%Session{} = session, limit \\ 3) do
    in_theme =
      for item <- Content.list_active_items(),
          item.current_version.theme == session.theme,
          into: %{},
          do: {item.id, item}

    in_theme
    |> Map.keys()
    |> Attempts.practiced_item_ids()
    |> Enum.reject(&(&1 == session.item_id))
    |> Enum.take(limit)
    |> Enum.map(&Session.answer_text(in_theme[&1]))
  end

  @doc "O que a tela mostra agora. Veja `FluencyLab.Drills.Session.View`."
  @spec view(Session.t()) :: Session.View.t()
  defdelegate view(session), to: Session

  @doc """
  Envia uma gravação: transcreve, julga as duas transcrições, grava a tentativa, o apoio que a tela vai
  mostrar e, com o áudio, o FLAC no S3, numa só transação, e devolve `{:ok, próxima}`. Com qualquer erro,
  nada fica gravado. Para os erros, veja o módulo.

  Na mesma transação da gravação, confere se a sessão está em dia: o dia de estudo é o mesmo de quando
  ela abriu, e a última tentativa do item nesse dia é a que ela conhece.

  Opções: `self_corrected: true`, que o detector vai preencher (docs/07, item 61), e `now:`, para testes.
  """
  @spec submit(Session.t(), Speech.input(), keyword()) ::
          {:ok, Session.t()} | {:error, submit_error()}
  def submit(%Session{} = session, input, opts \\ []) do
    {self_corrected, opts} = Keyword.pop(opts, :self_corrected, false)

    with :ok <- Session.check_awaiting(session),
         :ok <- check_pack(session),
         {:ok, speech} <- transcribe(input),
         {:ok, verdict} <- judge(session, speech.display.text),
         {:ok, proof} <- judge(session, speech.proof.text),
         judged = %{
           verdict: verdict,
           proof_verdict: proof,
           you: speech.display.text,
           self_corrected: self_corrected,
           rules: read_rules(Session.fired_rule_ids(verdict, proof))
         },
         {:ok, next, effects} <- Session.submit(session, judged),
         {:ok, attempt_id} <- record(session, speech, judged, effects, recording(input), opts) do
      {:ok, Session.put_attempt(next, attempt_id)}
    end
  end

  # A gravação que vai ao S3 com a tentativa. O texto digitado não tem.
  defp recording({:audio, %Audio{} = audio}), do: audio
  defp recording(_typed), do: nil

  @doc """
  *Try again* antes de enviar: só conta o descarte (docs/03, "Ouvinte exigente"), sem julgar nada, e a
  sessão fica como está. Opção: `now:`, para testes.
  """
  @spec discard(Session.t(), keyword()) :: {:ok, Session.t()} | {:error, term()}
  def discard(%Session{} = session, opts \\ []) do
    with {:ok, session} <- Session.discard(session) do
      case Attempts.record_discard(session.item_id, opts) do
        {:ok, _discard} -> {:ok, session}
        {:error, reason} -> {:error, {:record, reason}}
      end
    end
  end

  @doc "O botão da tela de feedback. Veja `FluencyLab.Drills.Session.advance/1`."
  @spec advance(Session.t()) :: {:ok, Session.t()} | {:error, {:invalid_event, Session.state()}}
  defdelegate advance(session), to: Session

  @doc """
  O botão PT da dica: a regra completa em português das regras da dica (`rule_pt`; docs/03, "Idioma e
  sotaque"), vazia numa dica sem regra, em que a tela só traduz a mensagem fixa. Registra `:pt_opened`.
  Fora da dica, `{:error, {:invalid_event, estado}}` (docs/07, item 61). Opção: `now:`, para testes.
  """
  @spec open_pt(Session.t(), keyword()) :: {:ok, [String.t()]} | {:error, term()}
  def open_pt(%Session{} = session, opts \\ []) do
    with {:ok, rule_ids} <- Session.hint_rule_ids(session),
         {:ok, _event} <- Attempts.record_support(session.attempt_id, :pt_opened, opts) do
      {:ok, Enum.map(read_rules(rule_ids), & &1.rule_pt)}
    end
  end

  @doc """
  A ficha aberta pelo feedback. Registra `:card_opened`, ligada à tentativa cujo feedback está na tela.
  Devolve `{:ok, %Card{}}` ou o erro `:no_feedback` ou `:unknown_card`. Opção: `now:`, para testes.

  O que se abre na barra lateral não conta (docs/03, "Estatísticas"): ali, a tela chama
  `FluencyLab.Content.get_card/1`, que não registra nada.
  """
  @spec open_card(Session.t(), String.t(), keyword()) :: {:ok, Card.t()} | {:error, term()}
  def open_card(session, contraction, opts \\ [])

  def open_card(%Session{attempt_id: nil}, _contraction, _opts), do: {:error, :no_feedback}

  def open_card(%Session{attempt_id: attempt_id}, contraction, opts) do
    with {:ok, _event} <-
           Attempts.record_support(attempt_id, :card_opened, [{:card, contraction} | opts]) do
      {:ok, Content.get_card(contraction)}
    end
  end

  defp interleave(items) do
    @types
    |> Enum.with_index()
    |> Enum.flat_map(fn {type, type_order} ->
      items
      |> Enum.filter(&(&1.type == type))
      |> Enum.with_index()
      |> Enum.map(fn {item, position} -> {{position, type_order}, item} end)
    end)
    |> Enum.sort_by(fn {key, _item} -> key end)
    |> Enum.map(fn {_key, item} -> item end)
  end

  defp read_rules(rule_ids) do
    rule_ids |> Enum.map(&Content.get_rule/1) |> Enum.reject(&is_nil/1)
  end

  # Antes de julgar: o Judge recebe o pacote da sessão, e com outro carregado no app o veredito seria
  # recusado na gravação de qualquer jeito.
  defp check_pack(%Session{pack: pack} = session) do
    case Content.current_load() do
      %Load{} = load ->
        if Load.pack(load) == pack, do: :ok, else: pack_changed(session, load.version)

      nil ->
        pack_changed(session, nil)
    end
  end

  defp pack_changed(%Session{pack: pack}, loaded) do
    {:error, {:pack_changed, %{session: pack.version, loaded: loaded}}}
  end

  defp transcribe(input) do
    case Speech.transcribe(input) do
      {:ok, %Transcription{} = speech} -> {:ok, speech}
      {:error, reason} -> {:error, {:speech, reason}}
    end
  end

  defp judge(%Session{item_id: item_id, pack: pack}, answer) do
    case Judge.judge(item_id, answer, pack) do
      {:ok, verdict} -> {:ok, verdict}
      {:error, reason} -> judge_error(reason, item_id, pack)
    end
  end

  # A resposta longa demais ou que não é fala vira não reconhecida, com a marca (veja o módulo). O resto
  # continua erro, e o pedido inválido, que é defeito nosso, deixa uma linha de log, sem o texto.
  defp judge_error(reason, item_id, pack) do
    case Verdict.unchecked(reason, pack) do
      {:ok, verdict} ->
        {:ok, verdict}

      :error ->
        if reason == :invalid_request,
          do: Logger.warning("drills: the judge refused the request for #{item_id} as invalid")

        {:error, {:judge, reason}}
    end
  end

  # A tentativa, o apoio que ela mostra e a gravação entram juntos: um apoio sem tentativa não diz nada, uma
  # tentativa gravada sem a sessão andar seria gravada de novo na repetição, e uma tentativa de voz sem o
  # áudio, ou um áudio sem tentativa, não servem a ninguém (docs/08, "A voz na tentativa"). A transação pede
  # a vaga de escrita no começo, então nada entra entre a conferência da sessão e a escrita.
  #
  # O envio ao S3 é o último passo antes do commit: se ele falha, a transação se desfaz, e o
  # `Recordings.after_rollback/1` decide se o objeto sai. Se o commit falha depois de um envio bom, o objeto
  # fica para a limpeza da subida (veja `FluencyLab.Recordings`).
  defp record(session, speech, judged, effects, audio, opts) do
    # Um instante só: o dia que se confere é o dia que se grava.
    opts = Keyword.put_new_lazy(opts, :now, &DateTime.utc_now/0)

    attrs =
      Map.merge(effects.attempt, %{
        item_id: session.item_id,
        verdict: judged.verdict,
        proof_verdict: judged.proof_verdict,
        transcription: speech,
        recording: audio
      })

    transaction =
      Repo.guard(fn ->
        Repo.transaction(
          fn ->
            with :ok <- check_fresh(session, opts),
                 {:ok, attempt} <- Attempts.record_attempt(attrs, opts),
                 :ok <- record_support(attempt.id, effects.support, opts),
                 :ok <- upload(attempt, audio) do
              attempt.id
            else
              {:error, reason} -> Repo.rollback(reason)
            end
          end,
          mode: :immediate
        )
      end)

    case transaction do
      {:ok, attempt_id} ->
        {:ok, attempt_id}

      {:error, {:stale_session, _why} = reason} ->
        {:error, reason}

      # Uma carga passou entre o julgamento e a gravação: é o mesmo caso de antes de julgar.
      {:error, {:pack_mismatch, %{expected: loaded}}} ->
        pack_changed(session, loaded.version)

      {:error, {:storage, reason, _key} = failure} ->
        Recordings.after_rollback(failure)
        {:error, {:record, {:storage, reason}}}

      {:error, reason} ->
        {:error, {:record, reason}}
    end
  end

  defp upload(_attempt, nil), do: :ok
  defp upload(attempt, %Audio{} = audio), do: Recordings.upload(attempt, audio)

  # A sessão ainda é a que viu o item: o dia de estudo não virou, e nenhuma tentativa do item entrou nele
  # desde que ela abriu, de outra aba ou de outro aparelho (docs/08, "Organização de Drills e Speech").
  defp check_fresh(%Session{} = session, opts) do
    date = Attempts.today(opts)

    cond do
      date != session.day ->
        {:error, {:stale_session, :day_changed}}

      Attempts.last_attempt_id(session.item_id, date) != session.seen_attempt_id ->
        {:error, {:stale_session, :item_changed}}

      true ->
        :ok
    end
  end

  defp record_support(attempt_id, kinds, opts) do
    Enum.reduce_while(kinds, :ok, fn kind, :ok ->
      case Attempts.record_support(attempt_id, kind, opts) do
        {:ok, _event} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end
end
