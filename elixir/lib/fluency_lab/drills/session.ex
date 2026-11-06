defmodule FluencyLab.Drills.Session do
  @moduledoc """
  A máquina de estados de um item do drill: pura, sem banco nem rede. O fluxo é o de docs/03, "Fluxo de
  correção", "Autocorreção" e "Ouvinte exigente", desenhado em `prototyping/esbocos/FlowDrill.dc.html`.

  | Estado | Evento | Próximo | Conta | Mostra |
  |---|---|---|---|---|
  | qualquer um que espera resposta | `discard/1` | o mesmo | só o descarte | |
  | idem | transcrições divergem, depois de um erro | `:done` | não (marca interna) | aviso breve |
  | idem | transcrições divergem, com pedidos sobrando | `:say_again` | não | pedido n de m |
  | idem | transcrições divergem, sem pedidos | `:not_understood` | não | bons exemplos |
  | idem | não reconhecida, depois de um erro | `:done` | não (marca interna) | aviso breve |
  | idem | não reconhecida, a primeira | `:not_recognized` | não | dica ou estrutura |
  | idem | não reconhecida, a segunda | `:not_recognized_again` | não | bons exemplos |
  | idem | errada, a primeira | `:hint` | sim | dica, só a dica |
  | idem | errada, depois de um erro | `:answer` | sim | passo 3 |
  | idem | certa com autocorreção | `:self_corrected` | sim | pede para repetir |
  | idem | certa | `:correct` | sim | você, o modelo e as outras formas |
  | `:correct` | `advance/1` | `:done` | | |
  | `:answer`, `:not_understood`, `:not_recognized_again` | `advance/1` | `:training` | | |
  | `:training` | qualquer resposta | `:done` | não (treino) | |

  Esperam resposta: `:prompt`, `:say_again`, `:hint`, `:not_recognized`, `:self_corrected` e `:training`.

  `submit/2` não grava nada: devolve a sessão seguinte e os efeitos, que `FluencyLab.Drills` aplica. Se a
  gravação falhar, quem chama fica com a sessão anterior, e a sessão não anda.

  A sessão que se perde depois de um primeiro erro reabre em `:hint`, por `resume_hint/3`. É o único
  estado em que se volta sem passar pela pista (decisão do usuário, 2026-11-02).

  A não reconhecida pode trazer a marca da resposta que não dá para conferir, `:too_long` ou `:not_speech`
  (`FluencyLab.Judge.Verdict.unchecked/2`), em `unchecked`, para a tela dizer o porquê (docs/03,
  "Gravação"). Ela vale só na não reconhecida em que veio.

  ## O que a sessão viu

  `pack` é o pacote carregado quando ela abriu, `day` é o dia de estudo, e `seen_attempt_id` é a última
  tentativa do item naquele dia que ela conhece: a que já existia ao abrir ou a que ela mesma gravou
  (`put_attempt/2`). Com isso, `FluencyLab.Drills` recusa a gravação de uma sessão desatualizada.

  ## O que fica guardado

  Da fala, só o que a tela está mostrando: a transcrição de exibição e os `span`, que somem na troca de
  estado. A transcrição de prova e os vereditos não ficam. Nada disso aparece num `inspect`, inclusive
  num relatório de crash de um LiveView que guarde a sessão num *assign*.
  """

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content.{Item, ItemVersion, Rule}
  alias FluencyLab.Drills.Phrase
  alias FluencyLab.Drills.Session.View
  alias FluencyLab.Judge.Verdict
  alias FluencyLab.Settings.Values

  # Na segunda não reconhecida, o app mostra os bons exemplos (docs/03, "Respostas pessoais").
  @not_recognized_limit 2

  # A regra fixa dela abre a ficha da contração (docs/03, "Contrações: como soam", "No app").
  @contractions_rule "P-CONTRACTIONS"

  @awaiting_answer [:prompt, :say_again, :hint, :not_recognized, :self_corrected, :training]
  @returns_tomorrow [:not_understood, :not_recognized, :internal_mark]
  @registers %{"formal" => :formal, "informal" => :informal, "neutral" => :neutral}

  @derive {Inspect, only: [:item_id, :state]}
  @enforce_keys [
    :item_id,
    :type,
    :pack,
    :prompt,
    :answer,
    :forms,
    :rule_ids,
    :repeat_limit
  ]
  defstruct @enforce_keys ++
              [
                :day,
                :seen_attempt_id,
                :first_words,
                :theme,
                :closure,
                :notice,
                :feedback,
                :attempt_id,
                :unchecked,
                state: :prompt,
                structure: [],
                rules: %{},
                contractions: [],
                after_error: false,
                repeats: 0,
                not_recognized: 0
              ]

  @type state ::
          :prompt
          | :say_again
          | :hint
          | :not_recognized
          | :self_corrected
          | :correct
          | :answer
          | :not_understood
          | :not_recognized_again
          | :training
          | :done

  @type t :: %__MODULE__{}

  @typedoc "O que `FluencyLab.Attempts` precisa gravar por causa da transição."
  @type effects :: %{
          attempt: %{
            kind: :drill | :training_repeat,
            after_error: boolean(),
            not_understood: boolean(),
            self_corrected: boolean()
          },
          support: [:hint_shown | :examples_seen]
        }

  @typedoc """
  Uma gravação julgada. `you` é a transcrição de exibição, e `rules`, as regras de `fired_rule_ids/2`,
  já lidas do banco. `self_corrected` vem do detector, quando ele existir (docs/07, item 61).
  """
  @type judged :: %{
          verdict: Verdict.t(),
          proof_verdict: Verdict.t(),
          you: String.t(),
          self_corrected: boolean(),
          rules: [Rule.t()]
        }

  @doc """
  A sessão de um item, com a versão atual em `current_version`. Opções:

    * `:values`: o `%Values{}` em vigor, de onde vêm os pedidos de repetição e as palavras da dica;
    * `:pack`: o pacote carregado, a versão e o `content_sha256` (`FluencyLab.Judge.pack()`);
    * `:day` e `:seen_attempt_id`: o dia de estudo e a última tentativa do item nele, de
      `Attempts.last_attempt_id/2`;
    * `:rules`: as regras do item, como `%Rule{}`;
    * `:contractions`: as contrações que têm ficha;
    * `:history`: o que já não contou hoje neste item, de `Attempts.not_counted_by_item/1`. Quem volta a
      um item no mesmo dia não ganha pedidos nem tentativas novas.
  """
  @spec new(Item.t(), keyword()) :: t()
  def new(%Item{current_version: %ItemVersion{} = version} = item, opts) do
    %Values{repeat_requests: limit, chunk_hint_words: words} = Keyword.fetch!(opts, :values)
    contractions = Keyword.get(opts, :contractions, [])
    history = Keyword.get(opts, :history, %{})
    texts = form_texts(item.type, version)

    %__MODULE__{
      item_id: item.id,
      type: item.type,
      theme: version.theme,
      pack: Keyword.fetch!(opts, :pack),
      day: Keyword.get(opts, :day),
      seen_attempt_id: Keyword.get(opts, :seen_attempt_id),
      prompt: prompt(item.type, version),
      answer: highlighted(item.type, version),
      forms: Enum.map(Enum.uniq(texts), &form(&1, version, contractions)),
      first_words: first_words(item.type, version, words),
      structure: version.structure || [],
      rule_ids: version.rule_ids,
      rules: rule_summaries(Keyword.get(opts, :rules, [])),
      contractions: contractions,
      repeat_limit: limit,
      repeats: Map.get(history, :repeat_request, 0),
      not_recognized: Map.get(history, :not_recognized, 0)
    }
  end

  @doc "Se a sessão espera uma gravação: `:ok` ou `{:error, {:invalid_event, estado}}`."
  @spec check_awaiting(t()) :: :ok | {:error, {:invalid_event, state()}}
  def check_awaiting(%__MODULE__{state: state}) when state in @awaiting_answer, do: :ok
  def check_awaiting(%__MODULE__{state: state}), do: {:error, {:invalid_event, state}}

  @doc """
  Se o item ficou encerrado hoje sem tentativa contada, pelo que não contou nele (docs/07, item 61):
  não entendido, marca interna ou a segunda não reconhecida. Ele só volta no dia seguinte.
  """
  @spec closed_today?(%{optional(atom()) => non_neg_integer()}) :: boolean()
  def closed_today?(not_counted) do
    Map.get(not_counted, :not_understood, 0) > 0 or Map.get(not_counted, :internal_mark, 0) > 0 or
      Map.get(not_counted, :not_recognized, 0) >= @not_recognized_limit
  end

  @doc """
  As regras que dispararam, para a dica: as da transcrição de exibição, de onde vem o trecho marcado, ou
  as da prova, se só nela alguma disparou.
  """
  @spec fired_rule_ids(Verdict.t(), Verdict.t()) :: [String.t()]
  def fired_rule_ids(%Verdict{hits: []}, %Verdict{hits: hits}), do: rule_ids_of(hits)
  def fired_rule_ids(%Verdict{hits: hits}, %Verdict{}), do: rule_ids_of(hits)

  @doc "As regras que dispararam numa tentativa gravada, pelo mesmo critério de `fired_rule_ids/2`."
  @spec fired_rule_ids(Attempt.t()) :: [String.t()]
  def fired_rule_ids(%Attempt{hits: [], proof_hits: rows}), do: rule_ids_of_rows(rows)
  def fired_rule_ids(%Attempt{hits: rows}), do: rule_ids_of_rows(rows)

  @doc """
  Reabre na dica a sessão que se perdeu depois de um primeiro erro, com a tentativa errada de
  `Attempts.pending_hint/2` e as regras de `fired_rule_ids/1`, já lidas do banco. A tela fica igual à
  original, e a nova tentativa vale normalmente. Nada é gravado de novo: o apoio aberto depois cita a
  tentativa original. Da gravação, só fica o que a tela mostra, e a transcrição de prova não entra.
  """
  @spec resume_hint(t(), Attempt.t(), [Rule.t()]) :: t()
  def resume_hint(%__MODULE__{state: :prompt} = session, %Attempt{} = attempt, rules) do
    session = %{session | rules: Map.merge(session.rules, rule_summaries(rules))}

    %{
      session
      | state: :hint,
        after_error: true,
        attempt_id: attempt.id,
        feedback: %{
          you: attempt.display_transcript,
          marked: attempt.hits |> Enum.map(& &1["span"]) |> Enum.uniq(),
          rule_ids: hint_rules(session, fired_rule_ids(attempt))
        }
    }
  end

  @doc """
  O que uma gravação julgada faz com a sessão. Devolve `{:ok, próxima, efeitos}`, sem gravar, ou
  `{:error, {:invalid_event, estado}}` num estado que não espera resposta.
  """
  @spec submit(t(), judged()) :: {:ok, t(), effects()} | {:error, {:invalid_event, state()}}
  def submit(%__MODULE__{} = session, judged) do
    with :ok <- check_awaiting(session) do
      {next, support} = step(session, judged)
      {:ok, next, effects(session, next, judged, support)}
    end
  end

  @doc "Um descarte antes do envio não muda nada (docs/03): só confere se a sessão espera uma gravação."
  @spec discard(t()) :: {:ok, t()} | {:error, {:invalid_event, state()}}
  def discard(%__MODULE__{} = session) do
    with :ok <- check_awaiting(session), do: {:ok, session}
  end

  @doc """
  O botão da tela de feedback: *Next* em `:correct`, *Say it out loud* no passo 3 e nos bons exemplos.
  """
  @spec advance(t()) :: {:ok, t()} | {:error, {:invalid_event, state()}}
  def advance(%__MODULE__{state: :correct} = session), do: {:ok, done(session)}

  def advance(%__MODULE__{state: state} = session)
      when state in [:answer, :not_understood, :not_recognized_again],
      do: {:ok, %{session | state: :training, feedback: nil, unchecked: nil}}

  def advance(%__MODULE__{state: state}), do: {:error, {:invalid_event, state}}

  @doc """
  Guarda a tentativa que a sessão acabou de gravar: é a do feedback na tela, a que o apoio aberto depois
  vai citar, e passa a ser a última do item que a sessão conhece.
  """
  @spec put_attempt(t(), pos_integer()) :: t()
  def put_attempt(%__MODULE__{} = session, attempt_id),
    do: %{session | attempt_id: attempt_id, seen_attempt_id: attempt_id}

  @doc """
  O que identifica o passo para a tela: o item e a última tentativa dele que a sessão viu, como
  `"W01-001-42"`, ou `"W01-001-0"` sem nenhuma. Sai só do banco: a sessão que um *reload* ou uma reconexão
  reabre no mesmo ponto tem o mesmo valor, e ele muda quando entra outra tentativa do item ou quando o item
  muda. É o id do gravador, que assim não perde a gravação ainda não enviada (docs/08, "A gravação no
  drill").
  """
  @spec step_key(t()) :: String.t()
  def step_key(%__MODULE__{item_id: item_id, seen_attempt_id: seen}),
    do: "#{item_id}-#{seen || 0}"

  @doc """
  As regras da dica na tela, as que o botão PT mostra (docs/03, "Idioma e sotaque"). Devolve `{:ok, ids}`,
  vazio numa dica sem regra, ou `{:error, {:invalid_event, estado}}` fora da dica: o botão PT só entra
  nela nesta entrega (docs/07, item 61).
  """
  @spec hint_rule_ids(t()) :: {:ok, [String.t()]} | {:error, {:invalid_event, state()}}
  def hint_rule_ids(%__MODULE__{state: state} = session) when state in [:hint, :not_recognized] do
    {:ok, Map.get(hint(session), :rule_ids, [])}
  end

  def hint_rule_ids(%__MODULE__{state: state}), do: {:error, {:invalid_event, state}}

  @doc "A resposta destacada de um item, com a versão atual em `current_version`."
  @spec answer_text(Item.t()) :: String.t()
  def answer_text(%Item{current_version: %ItemVersion{} = version} = item) do
    highlighted(item.type, version)
  end

  @doc "O que a tela mostra neste estado. Veja `FluencyLab.Drills.Session.View`."
  @spec view(t()) :: View.t()
  def view(%__MODULE__{} = session) do
    fill(
      %View{
        state: session.state,
        item_id: session.item_id,
        type: session.type,
        theme: session.theme,
        prompt: session.prompt,
        closure: session.closure,
        returns_tomorrow: session.closure in @returns_tomorrow
      },
      session
    )
  end

  # As transições: {próxima sessão, apoios mostrados por causa dela}.

  defp step(%__MODULE__{state: :training} = session, _judged), do: {done(session), []}

  defp step(%__MODULE__{} = session, judged) do
    transition(%{session | unchecked: nil}, result(judged), judged)
  end

  defp transition(%{after_error: true} = session, result, _judged)
       when result in [:diverged, :nao_reconhecido],
       do: {mark_internally(session), []}

  defp transition(%{repeats: repeats, repeat_limit: limit} = session, :diverged, _judged)
       when repeats < limit do
    {%{session | state: :say_again, repeats: repeats + 1, feedback: nil}, []}
  end

  defp transition(session, :diverged, _judged) do
    {%{session | state: :not_understood, closure: :not_understood, feedback: nil},
     [:examples_seen]}
  end

  defp transition(%{not_recognized: seen} = session, :nao_reconhecido, judged)
       when seen + 1 >= @not_recognized_limit do
    {%{
       session
       | state: :not_recognized_again,
         closure: :not_recognized,
         not_recognized: seen + 1,
         feedback: nil,
         unchecked: unchecked(judged)
     }, [:examples_seen]}
  end

  defp transition(%{not_recognized: seen} = session, :nao_reconhecido, judged) do
    {%{
       session
       | state: :not_recognized,
         not_recognized: seen + 1,
         feedback: feedback(judged, session.rule_ids),
         unchecked: unchecked(judged)
     }, [:hint_shown]}
  end

  defp transition(%{after_error: true} = session, :errado, judged) do
    session = remember_rules(session, judged)
    next = %{session | state: :answer, closure: :wrong, feedback: wrong_feedback(session, judged)}
    {next, examples_support(other_forms(next))}
  end

  defp transition(session, :errado, judged) do
    session = remember_rules(session, judged)

    {%{session | state: :hint, after_error: true, feedback: wrong_feedback(session, judged)},
     [:hint_shown]}
  end

  defp transition(session, :certo, %{self_corrected: true} = judged) do
    {%{session | state: :self_corrected, feedback: feedback(judged, [])}, []}
  end

  defp transition(session, :certo, judged) do
    next = %{session | state: :correct, closure: :correct, feedback: feedback(judged, [])}
    {next, examples_support(correct_forms(next))}
  end

  defp result(%{verdict: %Verdict{result: same}, proof_verdict: %Verdict{result: same}}), do: same
  defp result(_judged), do: :diverged

  # A marca da exibição, que é a fala na tela, ou a da prova, se só ela passou do limite.
  defp unchecked(%{verdict: verdict, proof_verdict: proof}) do
    Enum.find(verdict.review ++ proof.review, &(&1 in Verdict.unchecked_reasons()))
  end

  defp done(session), do: %{session | state: :done, feedback: nil}

  defp mark_internally(session) do
    done(%{session | closure: :internal_mark, notice: :could_not_judge})
  end

  defp effects(session, next, judged, support) do
    %{
      attempt: %{
        kind: if(session.state == :training, do: :training_repeat, else: :drill),
        after_error: session.after_error and session.state != :training,
        not_understood: next.state == :not_understood,
        self_corrected: judged.self_corrected
      },
      support: support
    }
  end

  defp examples_support([]), do: []
  defp examples_support(_forms), do: [:examples_seen]

  # O que fica da gravação enquanto a tela a mostra.

  defp feedback(judged, rule_ids) do
    %{you: judged.you, marked: marked(judged.verdict), rule_ids: rule_ids}
  end

  defp wrong_feedback(session, judged) do
    rule_ids = hint_rules(session, fired_rule_ids(judged.verdict, judged.proof_verdict))

    feedback(judged, rule_ids)
  end

  # A regra que disparou, se o app a conhece; senão, as do item (docs/03, "Fluxo de correção").
  defp hint_rules(session, fired) do
    case Enum.filter(fired, &Map.has_key?(session.rules, &1)) do
      [] -> session.rule_ids
      known -> known
    end
  end

  defp remember_rules(session, judged) do
    %{session | rules: Map.merge(session.rules, rule_summaries(judged.rules))}
  end

  defp marked(%Verdict{hits: hits}), do: hits |> Enum.map(& &1.span) |> Enum.uniq()

  defp rule_ids_of(hits), do: hits |> Enum.map(& &1.rule_id) |> Enum.uniq()

  defp rule_ids_of_rows(rows), do: rows |> Enum.map(& &1["rule_id"]) |> Enum.uniq()

  defp rule_summaries(rules) do
    Map.new(rules, fn %Rule{} = rule ->
      {rule.id,
       %{
         id: rule.id,
         title: rule.title,
         reminder: rule.reminder,
         rule_en: rule.rule_en,
         wrong: rule.wrong || []
       }}
    end)
  end

  # O que a tela mostra, estado a estado.

  defp fill(view, %{state: :say_again} = session) do
    %{view | repeat: %{request: session.repeats, limit: session.repeat_limit}}
  end

  defp fill(view, %{state: state} = session) when state in [:hint, :not_recognized] do
    %{
      with_you(view, session)
      | marked: session.feedback.marked,
        hint: hint(session),
        opens_cards: opens_cards(session),
        unchecked: session.unchecked
    }
  end

  defp fill(view, %{state: :self_corrected} = session), do: with_you(view, session)

  defp fill(view, %{state: :correct} = session) do
    %{with_you(view, session) | answer: answer_form(session), examples: correct_forms(session)}
  end

  defp fill(view, %{state: :answer} = session) do
    %{
      with_you(view, session)
      | marked: session.feedback.marked,
        opens_cards: opens_cards(session),
        answer: answer_form(session),
        examples: other_forms(session),
        rules: session.feedback.rule_ids |> Enum.map(&session.rules[&1]) |> Enum.reject(&is_nil/1)
    }
  end

  defp fill(view, %{state: :training, closure: :wrong} = session) do
    %{view | answer: answer_form(session), examples: other_forms(session)}
  end

  defp fill(view, %{state: state} = session)
       when state in [:not_understood, :not_recognized_again, :training] do
    %{view | examples: session.forms, unchecked: session.unchecked}
  end

  defp fill(view, %{state: :done} = session), do: %{view | notice: session.notice}
  defp fill(view, _session), do: view

  defp with_you(view, %{feedback: %{you: you}} = session) do
    %{view | you: you, you_contractions: contractions_in(you, session.contractions)}
  end

  # A dica (docs/03, "Fluxo de correção"): a regra que disparou ou as do item; não reconhecida, a regra
  # do item, as primeiras palavras na frase-ponte, que não tem regra, e a estrutura na pergunta pessoal.
  defp hint(%{state: :hint} = session), do: reminders(session, session.feedback.rule_ids)
  defp hint(%{type: :chunk} = session), do: %{kind: :first_words, words: session.first_words}
  defp hint(%{type: :frame} = session), do: %{kind: :structure, structure: session.structure}
  defp hint(session), do: reminders(session, session.rule_ids)

  defp reminders(session, rule_ids) do
    known = Enum.filter(rule_ids, &Map.has_key?(session.rules, &1))

    %{
      kind: :reminders,
      rule_ids: known,
      reminders: Enum.map(known, &session.rules[&1].reminder)
    }
  end

  defp opens_cards(%{feedback: %{marked: marked, rule_ids: rule_ids}} = session) do
    if @contractions_rule in rule_ids do
      marked
      |> Enum.flat_map(&contractions_in(&1, session.contractions))
      |> Enum.uniq()
    else
      []
    end
  end

  defp answer_form(session), do: Enum.find(session.forms, &(&1.text == session.answer))

  defp other_forms(session), do: Enum.reject(session.forms, &(&1.text == session.answer))

  # Depois do acerto, as outras formas: nem a modelo, que já está na tela, nem a que o usuário disse.
  defp correct_forms(%{feedback: %{you: you}} = session) do
    said = Phrase.words(you)
    session |> other_forms() |> Enum.reject(&(Phrase.words(&1.text) == said))
  end

  # O conteúdo do item, lido uma vez.

  defp prompt(:cue_pt, version), do: %{pt: version.prompt["pt"]}

  defp prompt(:transform, version) do
    %{from: version.prompt["from"], cue: version.prompt["cue"]}
  end

  defp prompt(:frame, version), do: %{question: version.prompt["question"]}
  defp prompt(:chunk, version), do: %{situation_pt: version.prompt["situation_pt"]}

  defp form_texts(:frame, version), do: [version.model_answer | version.examples]
  defp form_texts(_type, version), do: version.accepted

  # A destacada é sempre neutra (docs/03, "Fluxo de correção"): a primeira forma aceita neutra e, na
  # pergunta pessoal, a resposta modelo.
  defp highlighted(:frame, version), do: version.model_answer

  defp highlighted(_type, version) do
    Enum.find(version.accepted, hd(version.accepted), &(register(version, &1) == :neutral))
  end

  defp form(text, version, contractions) do
    %{
      text: text,
      register: register(version, text),
      note: get_in(version.notes, [text, "en"]),
      contractions: contractions_in(text, contractions)
    }
  end

  # O que não tem rótulo é neutro (data/README.md, "registers.json").
  defp register(version, text) do
    Map.fetch!(@registers, Map.get(version.registers, text, "neutral"))
  end

  # As primeiras palavras da primeira forma aceita, sem as reticências, que não são uma palavra.
  defp first_words(:chunk, version, count) do
    version.accepted
    |> hd()
    |> String.split()
    |> Enum.take_while(&(not String.contains?(&1, "...")))
    |> Enum.take(count)
    |> Enum.join(" ")
  end

  defp first_words(_type, _version, _count), do: nil

  defp contractions_in(text, contractions) do
    words =
      ~r/[\p{L}']+/u
      |> Regex.scan(text |> String.replace("’", "'") |> String.downcase())
      |> List.flatten()

    Enum.filter(contractions, &(String.downcase(&1) in words))
  end
end
