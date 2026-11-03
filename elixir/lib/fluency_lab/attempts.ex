defmodule FluencyLab.Attempts do
  @moduledoc """
  O histórico de aprendizagem: cada tentativa, o apoio usado, os descartes e a nota do dia (docs/03,
  "Estatísticas (sempre gravadas)"; docs/07, itens 21, 59 e 61). O esquema está em docs/08.

  Quem conduz o drill passa o que já aconteceu: o veredito do `Judge` para cada transcrição e o ponto
  do fluxo em que a tentativa está. Aqui ninguém conduz nada, nem chama o `Judge`.

  ## Erros de `record_attempt/2`

    * `:fake_speech_refused`: tentativa digitada fora do desenvolvimento (docs/07, item 61);
    * `{:invalid, campos}`: os nomes dos campos errados, nunca os valores;
    * `:no_pack`: nenhum pacote carregado;
    * `:unknown_item`, `:retired_item`: o item não existe ou saiu do pacote;
    * `{:pack_mismatch, %{expected: versão, got: versão}}`: o veredito veio de outra versão do pacote
      que a carregada agora. Nada é gravado (docs/03, regra 8 da carga);
    * `{:database, mensagem}`: o banco recusou, inclusive por ter tentativas de outra origem.

  ## A fala do usuário

  As transcrições e os `span` não aparecem num `inspect` nem num log: `Transcripts` e `Attempt`
  os escondem, a gravação não registra os parâmetros da consulta, e os erros só trazem átomos,
  versões e as mensagens do banco, que não citam valores.
  """

  import Ecto.Query

  alias FluencyLab.Attempts.{Attempt, Clock, Discard, Outcome, SupportEvent, Transcripts}
  alias FluencyLab.Content
  alias FluencyLab.Content.{Card, Item}
  alias FluencyLab.Judge.{Hit, Verdict}
  alias FluencyLab.Repo
  alias FluencyLab.Settings

  @known_fields [
    :item_id,
    :verdict,
    :proof_verdict,
    :transcripts,
    :speech_origin,
    :speech_model,
    :kind,
    :after_error,
    :not_understood,
    :self_corrected
  ]

  @type record_error ::
          :fake_speech_refused
          | {:invalid, [atom()]}
          | :no_pack
          | :unknown_item
          | :retired_item
          | {:pack_mismatch, %{expected: String.t(), got: String.t()}}
          | {:database, String.t()}

  @doc """
  Grava uma gravação enviada. A data local e o instante saem do relógio, e o item, a versão, o pacote
  e o `Settings` saem do banco, na hora de gravar, e ficam na linha para sempre.

  Obrigatórios:

    * `:item_id`;
    * `:verdict` e `:proof_verdict`: o `%Verdict{}` de cada transcrição, que vira `display_result` e
      `proof_result`. Se os resultados diferem, as transcrições divergiram;
    * `:transcripts`: `%Transcripts{display: _, proof: _}`;
    * `:speech_origin`: `:fake` (digitado) ou `:local`, e `:speech_model`: a identificação que o
      `Speech` der.

  Opcionais:

    * `:kind`: `:drill` (o padrão), `:training_repeat` ou `:end_of_day`;
    * `:after_error`: `true` na nova tentativa depois de um erro. Se ela não der para julgar, vira a
      marca interna, em vez de não reconhecida ou de pedido de repetição;
    * `:not_understood`: `true` na gravação que diverge depois de esgotados os pedidos de repetição;
    * `:self_corrected`: `true` quando o detector vier. A certa vale `points_self_corrected`.

  O que cada combinação vale está em `FluencyLab.Attempts.Outcome`. Opção: `now:`, um instante em UTC,
  para testes. Para os erros, veja o módulo.
  """
  @spec record_attempt(map(), keyword()) :: {:ok, Attempt.t()} | {:error, record_error()}
  def record_attempt(attrs, opts \\ [])

  def record_attempt(attrs, opts) when is_map(attrs) do
    with {:ok, input} <- parse(attrs),
         :ok <- check_origin(input.speech_origin) do
      now = opts |> Keyword.get(:now, DateTime.utc_now()) |> usec()

      guard_database(fn ->
        Repo.transaction(fn -> write_attempt(input, now) end, mode: :immediate)
      end)
    end
  end

  def record_attempt(_attrs, _opts), do: {:error, {:invalid, [:attrs]}}

  @doc """
  Registra um apoio usado na tela, ligado à tentativa cujo feedback o mostrou. Tipos:
  `:hint_shown`, `:examples_seen`, `:pt_opened` e `:card_opened`, este com `card: "I'm"`.

  O que se abre na barra lateral não conta: nesse caso, quem chama não registra (docs/03). Os pedidos
  de repetição não passam por aqui, porque cada um já é uma tentativa com `:repeat_request`.

  Devolve `{:ok, %SupportEvent{}}` ou o erro `:unknown_attempt`, `:unknown_card`, `{:invalid, campos}`
  ou `{:database, mensagem}`.
  """
  @spec record_support(integer(), SupportEvent.kind(), keyword()) ::
          {:ok, SupportEvent.t()} | {:error, term()}
  def record_support(attempt_id, kind, opts \\ []) do
    card = Keyword.get(opts, :card)

    cond do
      kind not in SupportEvent.kinds() ->
        {:error, {:invalid, [:kind]}}

      kind == :card_opened != is_binary(card) ->
        {:error, {:invalid, [:card]}}

      not is_integer(attempt_id) ->
        {:error, {:invalid, [:attempt_id]}}

      true ->
        guard_database(fn -> write_support(attempt_id, kind, card, opts) end)
    end
  end

  @doc """
  Conta uma gravação descartada antes do envio. Devolve `{:ok, %Discard{}}` ou o erro
  `:unknown_item` ou `{:database, mensagem}`. Opção: `now:`, para testes.
  """
  @spec record_discard(String.t(), keyword()) :: {:ok, Discard.t()} | {:error, term()}
  def record_discard(item_id, opts \\ []) do
    now = opts |> Keyword.get(:now, DateTime.utc_now()) |> usec()

    guard_database(fn ->
      if Repo.exists?(from i in Item, where: i.id == ^item_id) do
        Repo.insert(%Discard{
          item_id: item_id,
          practiced_on: Clock.local_date(now),
          discarded_at: now
        })
      else
        {:error, :unknown_item}
      end
    end)
  end

  @doc "A data local de agora, a mesma que `record_attempt/2` gravaria. Opção: `now:`, para testes."
  @spec today(keyword()) :: Date.t()
  def today(opts \\ []) do
    opts |> Keyword.get(:now, DateTime.utc_now()) |> Clock.local_date()
  end

  @doc """
  A nota do item no dia: a média das tentativas que contam, arredondada para baixo (docs/03; docs/07,
  item 59). Sem nenhuma que conte, `nil`, que é diferente de 0.
  """
  @spec day_score(String.t(), Date.t()) :: non_neg_integer() | nil
  def day_score(item_id, %Date{} = date) do
    date |> counted_on() |> where([a], a.item_id == ^item_id) |> scores() |> Map.get(item_id)
  end

  @doc "As notas do dia, só dos itens com alguma tentativa que conte: `%{item_id => nota}`."
  @spec day_scores(Date.t()) :: %{String.t() => non_neg_integer()}
  def day_scores(%Date{} = date), do: date |> counted_on() |> scores()

  @doc """
  A média das notas dos itens no dia, arredondada para baixo, para a tela Hoje. Cada item pesa igual,
  com a mesma nota que a tela mostra para ele. Sem nenhum item com nota, `nil`.
  """
  @spec day_average(Date.t()) :: non_neg_integer() | nil
  def day_average(%Date{} = date) do
    case Map.values(day_scores(date)) do
      [] -> nil
      scores -> floor_mean(Enum.sum(scores), length(scores))
    end
  end

  @doc "Os itens que já têm tentativa que contou no dia, os que o drill pula (docs/07, item 61)."
  @spec counted_item_ids(Date.t()) :: MapSet.t(String.t())
  def counted_item_ids(%Date{} = date) do
    date
    |> counted_on()
    |> select([a], a.item_id)
    |> distinct(true)
    |> Repo.all()
    |> MapSet.new()
  end

  @doc """
  Os itens que já contaram em algum dia, do praticado por último ao mais antigo. Serve às frases do tema na
  barra lateral do drill (docs/07, item 58).
  """
  @spec practiced_item_ids() :: [String.t()]
  def practiced_item_ids do
    Repo.all(
      from a in Attempt,
        where: a.counted,
        group_by: a.item_id,
        order_by: [desc: max(a.id)],
        select: a.item_id
    )
  end

  @doc """
  O que não contou no dia, por item e por motivo: `%{item_id => %{not_recognized: 2, ...}}`. Com isso,
  quem conduz o drill sabe o que ficou encerrado no dia sem tentativa contada e quantos pedidos de
  repetição já foram feitos.
  """
  @spec not_counted_by_item(Date.t()) :: %{String.t() => %{atom() => pos_integer()}}
  def not_counted_by_item(%Date{} = date) do
    from(a in Attempt,
      where: a.practiced_on == ^date and a.counted == false,
      group_by: [a.item_id, a.not_counted_reason],
      select: {a.item_id, a.not_counted_reason, count(a.id)}
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), fn {_item_id, reason, count} -> {reason, count} end)
    |> Map.new(fn {item_id, reasons} -> {item_id, Map.new(reasons)} end)
  end

  @doc """
  A tentativa em que o item parou na dica no dia, para reabrir uma sessão perdida (decisão do usuário,
  2026-11-02), ou `nil`. Vale quando a última tentativa do item no dia, de qualquer tipo:

    * é a única errada contada do dia. A tentativa não guarda `after_error`, e a segunda errada do mesmo
      item é a que vai ao passo 3;
    * foi julgada na carga em uso. Depois de outra carga, a dica pode não valer mais.

  A única exceção é uma segunda errada logo depois da meia-noite, com a primeira no dia anterior: ela
  parece a primeira do dia novo. O descarte não é tentativa, então não muda nada.
  """
  @spec pending_hint(String.t(), Date.t()) :: Attempt.t() | nil
  def pending_hint(item_id, %Date{} = date) do
    case pending_hints(date) do
      nil -> nil
      query -> query |> where([a], a.item_id == ^item_id) |> Repo.one()
    end
  end

  @doc "Os itens parados na dica no dia, como em `pending_hint/2`, que continuam na fila."
  @spec pending_hint_item_ids(Date.t()) :: MapSet.t(String.t())
  def pending_hint_item_ids(%Date{} = date) do
    case pending_hints(date) do
      nil -> MapSet.new()
      query -> query |> select([a], a.item_id) |> Repo.all() |> MapSet.new()
    end
  end

  defp pending_hints(date) do
    with %Content.Load{id: load_id} <- Content.current_load() do
      last =
        from a in Attempt,
          where: a.practiced_on == ^date,
          group_by: a.item_id,
          select: %{id: max(a.id)}

      one_wrong =
        from a in Attempt,
          where: a.practiced_on == ^date and a.counted == true and a.result == :errado,
          group_by: a.item_id,
          having: count(a.id) == 1,
          select: %{item_id: a.item_id}

      # A tentativa contada é sempre de `kind: :drill`: uma restrição do banco garante.
      from a in Attempt,
        join: l in subquery(last),
        on: a.id == l.id,
        join: w in subquery(one_wrong),
        on: a.item_id == w.item_id,
        where: a.counted == true and a.result == :errado and a.content_load_id == ^load_id
    end
  end

  @doc """
  O apoio usado num item, nas tentativas daquele dia: `hint_shown`, `examples_seen`, `card_opened`,
  `pt_opened`, `repeat_requests` e `discards`. Um apoio aberto depois da meia-noite vale para o dia da
  tentativa que o mostrou.
  """
  @spec support_summary(String.t(), Date.t()) :: %{atom() => non_neg_integer()}
  def support_summary(item_id, %Date{} = date) do
    events =
      Repo.all(
        from e in SupportEvent,
          join: a in assoc(e, :attempt),
          where: a.item_id == ^item_id and a.practiced_on == ^date,
          group_by: e.kind,
          select: {e.kind, count(e.id)}
      )

    repeat_requests =
      Repo.aggregate(
        from(a in Attempt,
          where:
            a.item_id == ^item_id and a.practiced_on == ^date and
              a.not_counted_reason == :repeat_request
        ),
        :count
      )

    discards =
      Repo.aggregate(
        from(d in Discard, where: d.item_id == ^item_id and d.practiced_on == ^date),
        :count
      )

    SupportEvent.kinds()
    |> Map.new(&{&1, 0})
    |> Map.merge(Map.new(events))
    |> Map.merge(%{repeat_requests: repeat_requests, discards: discards})
  end

  # A gravação da tentativa, numa transação com a vaga de escrita pedida no começo (veja `Content.Loader`).
  # Assim, nenhuma carga de pacote passa entre a conferência da versão e a gravação.

  defp write_attempt(input, now) do
    with {:ok, load} <- current_load(),
         {:ok, item} <- active_item(input.item_id),
         :ok <- check_pack(input, load),
         settings = Settings.current(),
         {:ok, outcome} <- Outcome.evaluate(outcome_input(input), settings.values) do
      date = Clock.local_date(now)

      %Attempt{
        practiced_on: date,
        attempted_at: now,
        item_id: item.id,
        item_version_id: item.current_version_id,
        content_load_id: load.id,
        settings_version_id: settings.id,
        drill_type: item.type,
        speech_origin: input.speech_origin,
        speech_model: input.speech_model,
        kind: input.kind,
        display_result: input.verdict.result,
        proof_result: input.proof_verdict.result,
        result: outcome.result,
        hits: Enum.map(input.verdict.hits, &hit_row/1),
        proof_hits: Enum.map(input.proof_verdict.hits, &hit_row/1),
        review: Enum.uniq(input.verdict.review ++ input.proof_verdict.review),
        self_corrected: input.self_corrected,
        counted: outcome.counted,
        not_counted_reason: outcome.not_counted_reason,
        points: outcome.points,
        tries_to_correct: tries_to_correct(outcome, item.id, date),
        display_transcript: input.transcripts.display,
        proof_transcript: input.transcripts.proof
      }
      # `log: false`: o log de consultas do Ecto escreve os parâmetros, e aqui eles são a fala.
      |> Repo.insert!(log: false)
    else
      {:error, reason} -> Repo.rollback(reason)
    end
  end

  defp current_load do
    case Content.current_load() do
      nil -> {:error, :no_pack}
      load -> {:ok, load}
    end
  end

  defp active_item(item_id) do
    case Repo.get(Item, item_id) do
      nil -> {:error, :unknown_item}
      %Item{retired_load_id: nil} = item -> {:ok, item}
      %Item{} -> {:error, :retired_item}
    end
  end

  defp check_pack(%{verdict: verdict, proof_verdict: proof}, load) do
    case Enum.find([verdict, proof], &(&1.pack_version != load.version)) do
      nil ->
        :ok

      %Verdict{pack_version: got} ->
        {:error, {:pack_mismatch, %{expected: load.version, got: got}}}
    end
  end

  defp outcome_input(input) do
    input
    |> Map.take([:kind, :after_error, :not_understood, :self_corrected])
    |> Map.merge(%{
      display_result: input.verdict.result,
      proof_result: input.proof_verdict.result
    })
  end

  # Quantas tentativas contadas até este acerto, nele incluído, desde o acerto anterior do mesmo dia.
  defp tries_to_correct(%{counted: true, result: :certo}, item_id, date) do
    counted = date |> counted_on() |> where([a], a.item_id == ^item_id)
    last_correct = Repo.one(from a in counted, where: a.result == :certo, select: max(a.id))
    since = if last_correct, do: from(a in counted, where: a.id > ^last_correct), else: counted

    Repo.aggregate(since, :count) + 1
  end

  defp tries_to_correct(_outcome, _item_id, _date), do: nil

  defp hit_row(%Hit{} = hit) do
    hit |> Map.from_struct() |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  defp write_support(attempt_id, kind, card, opts) do
    cond do
      not Repo.exists?(from a in Attempt, where: a.id == ^attempt_id) ->
        {:error, :unknown_attempt}

      card && not Repo.exists?(from c in Card, where: c.contraction == ^card) ->
        {:error, :unknown_card}

      true ->
        now = opts |> Keyword.get(:now, DateTime.utc_now()) |> usec()

        Repo.insert(%SupportEvent{
          attempt_id: attempt_id,
          kind: kind,
          card_contraction: card,
          occurred_at: now
        })
    end
  end

  defp counted_on(date) do
    from a in Attempt, where: a.practiced_on == ^date and a.counted == true
  end

  # Os pontos já ficam gravados com a versão do `Settings` que valia, então a nota não olha a atual.
  defp scores(query) do
    query
    |> group_by([a], a.item_id)
    |> select([a], {a.item_id, sum(a.points), count(a.id)})
    |> Repo.all()
    |> Map.new(fn {item_id, sum, count} -> {item_id, floor_mean(sum, count)} end)
  end

  # Os pontos ficam entre 0 e 100, então a divisão inteira é o arredondamento para baixo.
  defp floor_mean(sum, count), do: div(sum, count)

  defp check_origin(:fake) do
    if Application.get_env(:fluency_lab, __MODULE__, [])[:allow_fake_speech] == true,
      do: :ok,
      else: {:error, :fake_speech_refused}
  end

  defp check_origin(:local), do: :ok

  defp parse(attrs) do
    input = %{
      item_id: attrs[:item_id],
      verdict: attrs[:verdict],
      proof_verdict: attrs[:proof_verdict],
      transcripts: attrs[:transcripts],
      speech_origin: attrs[:speech_origin],
      speech_model: attrs[:speech_model],
      kind: Map.get(attrs, :kind, :drill),
      after_error: Map.get(attrs, :after_error, false),
      not_understood: Map.get(attrs, :not_understood, false),
      self_corrected: Map.get(attrs, :self_corrected, false)
    }

    unknown = attrs |> Map.keys() |> Enum.reject(&(&1 in @known_fields))
    unknown = if unknown == [], do: [], else: [:unknown_field]
    wrong = for {field, value} <- input, not valid?(field, value), do: field

    case Enum.sort(unknown ++ wrong) do
      [] -> {:ok, input}
      fields -> {:error, {:invalid, fields}}
    end
  end

  defp valid?(:item_id, value), do: is_binary(value) and value != ""
  defp valid?(:speech_model, value), do: is_binary(value) and value != ""
  defp valid?(:speech_origin, value), do: value in [:fake, :local]
  defp valid?(:kind, value), do: value in [:drill, :training_repeat, :end_of_day]
  defp valid?(:verdict, value), do: valid_verdict?(value)
  defp valid?(:proof_verdict, value), do: valid_verdict?(value)

  defp valid?(:transcripts, %Transcripts{display: display, proof: proof}),
    do: text?(display) and text?(proof)

  defp valid?(:transcripts, _value), do: false
  defp valid?(_flag, value), do: is_boolean(value)

  defp text?(value), do: is_binary(value) and String.valid?(value)

  defp valid_verdict?(%Verdict{result: result, hits: hits, review: review}) do
    result in [:certo, :errado, :nao_reconhecido] and is_list(hits) and is_list(review) and
      Enum.all?(hits, &is_struct(&1, Hit)) and
      Enum.all?(review, &(&1 in [:conflito, :lacuna_aberta, :reticencias, :nao_reconhecido]))
  end

  defp valid_verdict?(_value), do: false

  # O instante sempre em microssegundos, mesmo vindo de um teste com ~U[... 12:00:00Z].
  defp usec(%DateTime{microsecond: {value, _precision}} = now),
    do: %{now | microsecond: {value, 6}}

  defp guard_database(fun) do
    fun.()
  rescue
    error in [Exqlite.Error, Ecto.ConstraintError, DBConnection.ConnectionError] ->
      {:error, {:database, Exception.message(error)}}
  end
end
