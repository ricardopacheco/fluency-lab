defmodule FluencyLab.Drills do
  @moduledoc """
  Conduz o drill: a fila do dia, a pista, a transcrição, o julgamento, a dica, a nova tentativa e os bons
  exemplos (docs/08, "Contextos"). As decisões do fluxo ficam em `FluencyLab.Drills.Session`, que é pura.
  Aqui se lê o `Content` e o `Settings`, se chama o `Speech` e o `Judge`, e se grava pelo `Attempts`.

  Cada função que muda algo recebe a sessão e devolve a próxima. Num erro, a sessão continua sendo a
  que quem chama já tem: ela não anda, e repetir depois funciona.

  ## Erros de `submit/3`

    * `{:judge, motivo}`: nada foi julgado nem gravado (docs/03, regra 8 da carga). `motivo` é o erro de
      `FluencyLab.Judge.judge/3`: `:no_pack`, `{:unavailable, _}`, `{:pack_mismatch, _}` e os demais;
    * `{:speech, motivo}`: nada foi julgado nem gravado. Na release, sem `Speech` real, é `:not_configured`;
    * `{:pack_changed, %{session: versão, loaded: versão}}`: uma carga passou desde o começo da sessão, e
      o que está na tela pode não ser mais o item. Quem chama pede o próximo a `next_session/1`;
    * `{:record, motivo}`: o `Attempts` recusou, com os erros de `record_attempt/2`, e nada ficou gravado;
    * `{:invalid_event, estado}`: a sessão não espera uma gravação neste estado.

  ## A fala do usuário

  Os erros só trazem átomos e versões, e a transcrição fica fora de log e `inspect`, como em
  `FluencyLab.Speech`, `FluencyLab.Attempts` e na `Session`.
  """

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.Transcripts
  alias FluencyLab.Content
  alias FluencyLab.Content.{Card, Item}
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Repo
  alias FluencyLab.Settings
  alias FluencyLab.Speech
  alias FluencyLab.Speech.Transcription

  # A ordem da fila, a mesma do pacote (data/README.md, "items.jsonl").
  @types [:cue_pt, :transform, :frame, :chunk]

  @type submit_error ::
          {:judge, Judge.judge_error()}
          | {:speech, Speech.error()}
          | {:pack_changed, %{session: String.t(), loaded: String.t() | nil}}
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
  """
  @spec next_session(keyword()) :: {:ok, Session.t()} | :finished | {:error, :no_pack}
  def next_session(opts \\ []) do
    case {Content.current_version(), queue(opts).items} do
      {nil, _items} -> {:error, :no_pack}
      {_version, []} -> :finished
      {_version, [item_id | _]} -> start(item_id, opts)
    end
  end

  @doc """
  A sessão de um item, na pista ou, se ele parou na dica depois de um primeiro erro, de volta à dica, sem
  gravar nada. Devolve `{:ok, sessão}` ou o erro `:no_pack`, `:unknown_item` ou `:retired_item`.
  Opção: `now:`, para testes.
  """
  @spec start(String.t(), keyword()) ::
          {:ok, Session.t()} | {:error, :no_pack | :unknown_item | :retired_item}
  def start(item_id, opts \\ []) do
    with {:ok, version} <- loaded_version(),
         {:ok, item} <- active_item(item_id) do
      date = Attempts.today(opts)

      session =
        Session.new(item,
          values: Settings.current().values,
          pack_version: version,
          rules: read_rules(item.current_version.rule_ids),
          contractions: Enum.map(Content.list_active_cards(), & &1.contraction),
          history: Map.get(Attempts.not_counted_by_item(date), item_id, %{})
        )

      {:ok, resume_if_pending(session, Attempts.pending_hint(item_id, date))}
    end
  end

  defp resume_if_pending(session, nil), do: session

  defp resume_if_pending(session, attempt) do
    Session.resume_hint(session, attempt, read_rules(Session.fired_rule_ids(attempt)))
  end

  @doc """
  O que esta instalação aceita como resposta: `:typed`, só com o `Speech` falso, ou `:none`, na release,
  enquanto não existe `Speech` real. A tela não oferece o que não funcionaria (docs/07, item 61).
  """
  @spec input_mode() :: Speech.input_mode()
  defdelegate input_mode(), to: Speech

  @doc """
  As respostas destacadas de outros itens do mesmo tema já praticados, os mais recentes primeiro, para a
  barra lateral (docs/07, item 58). Lê o que já existe, e nada aqui conta como apoio usado.
  """
  @spec practiced_in_theme(Session.t(), pos_integer()) :: [String.t()]
  def practiced_in_theme(%Session{} = session, limit \\ 3) do
    active = Map.new(Content.list_active_items(), &{&1.id, &1})

    Attempts.practiced_item_ids()
    |> Enum.reject(&(&1 == session.item_id))
    |> Enum.flat_map(&List.wrap(active[&1]))
    |> Enum.filter(&(&1.current_version.theme == session.theme))
    |> Enum.take(limit)
    |> Enum.map(&Session.answer_text/1)
  end

  @doc "O que a tela mostra agora. Veja `FluencyLab.Drills.Session.View`."
  @spec view(Session.t()) :: Session.View.t()
  defdelegate view(session), to: Session

  @doc """
  Envia uma gravação: transcreve, julga as duas transcrições, grava a tentativa e o apoio que a tela vai
  mostrar, numa só transação, e devolve `{:ok, próxima}`. Com qualquer erro, nada fica gravado. Para os
  erros, veja o módulo.

  Opções: `self_corrected: true`, que o detector vai preencher (docs/07, item 61), e `now:`, para testes.
  """
  @spec submit(Session.t(), Speech.input(), keyword()) ::
          {:ok, Session.t()} | {:error, submit_error()}
  def submit(%Session{} = session, input, opts \\ []) do
    {self_corrected, opts} = Keyword.pop(opts, :self_corrected, false)

    with :ok <- Session.check_awaiting(session),
         :ok <- check_pack(session),
         {:ok, speech} <- transcribe(input),
         {:ok, verdict} <- judge(session, speech.display),
         {:ok, proof} <- judge(session, speech.proof),
         judged = %{
           verdict: verdict,
           proof_verdict: proof,
           you: speech.display,
           self_corrected: self_corrected,
           rules: read_rules(Session.fired_rule_ids(verdict, proof))
         },
         {:ok, next, effects} <- Session.submit(session, judged),
         {:ok, attempt_id} <- record(session, speech, judged, effects, opts) do
      {:ok, Session.put_attempt(next, attempt_id)}
    end
  end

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

  defp loaded_version do
    case Content.current_version() do
      nil -> {:error, :no_pack}
      version -> {:ok, version}
    end
  end

  defp active_item(item_id) do
    case Content.get_item(item_id) do
      nil -> {:error, :unknown_item}
      %Item{retired_load_id: nil} = item -> {:ok, item}
      %Item{} -> {:error, :retired_item}
    end
  end

  defp read_rules(rule_ids) do
    rule_ids |> Enum.map(&Content.get_rule/1) |> Enum.reject(&is_nil/1)
  end

  defp check_pack(%Session{pack_version: version}) do
    case Content.current_version() do
      ^version -> :ok
      loaded -> {:error, {:pack_changed, %{session: version, loaded: loaded}}}
    end
  end

  defp transcribe(input) do
    case Speech.transcribe(input) do
      {:ok, %Transcription{} = speech} -> {:ok, speech}
      {:error, reason} -> {:error, {:speech, reason}}
    end
  end

  defp judge(%Session{item_id: item_id, pack_version: version}, answer) do
    case Judge.judge(item_id, answer, version) do
      {:ok, verdict} -> {:ok, verdict}
      {:error, reason} -> {:error, {:judge, reason}}
    end
  end

  # A tentativa e o apoio que ela mostra entram juntos: um apoio sem tentativa não diz nada, e uma tentativa
  # gravada sem a sessão andar seria gravada de novo na repetição.
  defp record(session, speech, judged, effects, opts) do
    attrs =
      Map.merge(effects.attempt, %{
        item_id: session.item_id,
        verdict: judged.verdict,
        proof_verdict: judged.proof_verdict,
        transcripts: %Transcripts{display: speech.display, proof: speech.proof},
        speech_origin: speech.origin,
        speech_model: speech.model
      })

    transaction =
      guard_database(fn ->
        Repo.transaction(
          fn ->
            with {:ok, attempt} <- Attempts.record_attempt(attrs, opts),
                 :ok <- record_support(attempt.id, effects.support, opts) do
              attempt.id
            else
              {:error, reason} -> Repo.rollback(reason)
            end
          end,
          mode: :immediate
        )
      end)

    with {:error, reason} <- transaction, do: {:error, {:record, reason}}
  end

  defp record_support(attempt_id, kinds, opts) do
    Enum.reduce_while(kinds, :ok, fn kind, :ok ->
      case Attempts.record_support(attempt_id, kind, opts) do
        {:ok, _event} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp guard_database(fun) do
    fun.()
  rescue
    error in [Exqlite.Error, DBConnection.ConnectionError] ->
      {:error, {:database, Exception.message(error)}}
  end
end
