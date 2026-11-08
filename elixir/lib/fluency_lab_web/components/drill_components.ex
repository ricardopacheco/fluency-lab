defmodule FluencyLabWeb.DrillComponents do
  @moduledoc """
  As peças da tela do drill, uma por estado de `FluencyLab.Drills.Session.View`. O texto de aprendizado vem
  sempre da `View` ou da ficha, e as mensagens fixas ficam no Gettext. O desenho vem de
  `prototyping/esbocos/` e dos componentes de `prototyping/design-system/components/`.

  Nada aqui guarda estado nem grava: os eventos (`phx-click`, `phx-submit`) são de
  `FluencyLabWeb.DrillLive`. A gravação (`audio_recorder/1`), a barra de progresso e os avisos servem também à
  tela do benchmark, `FluencyLabWeb.BenchmarkLive`.
  """
  use FluencyLabWeb, :html

  alias FluencyLab.Content.Card
  alias FluencyLab.Drills.Session.View
  alias FluencyLabWeb.DrillText

  # Quantas formas a lista mostra antes de "N more ways" (DS, ExampleList).
  @examples_shown 3

  @kind "text-caption uppercase tracking-[.04em] text-base-muted"
  @muted "text-body-sm text-base-muted"

  @doc "A tela de um estado, sem o topo e a barra lateral."
  attr :view, View, required: true
  attr :input_mode, :atom, required: true
  attr :connected, :boolean, required: true
  attr :form_key, :integer, default: 0
  attr :pt, :map, default: nil
  attr :error, :string, default: nil
  attr :judge_warning, :string, default: nil

  attr :recording, :map,
    default: nil,
    doc:
      "Só no modo `:audio`: `%{upload, limit_ms, countdown_ms, key, progress}`, o upload `:audio`, os " <>
        "limites, o id do gravador e o progresso do envio (`nil`, de 0 a 100 ou `:checking`)."

  def stage(%{view: %View{state: state}} = assigns)
      when state in [:prompt, :say_again, :hint, :not_recognized, :self_corrected] do
    ~H"""
    <.cue view={@view} />
    <.say_again :if={@view.state == :say_again} view={@view} />
    <.hint_card
      :if={@view.state in [:hint, :not_recognized]}
      view={@view}
      pt={@pt}
      connected={@connected}
    />
    <.self_corrected :if={@view.state == :self_corrected} view={@view} />
    <div class="flex-1" />
    <.notices error={@error} judge_warning={@judge_warning} />
    <.recorder
      input_mode={@input_mode}
      connected={@connected}
      form_key={@form_key}
      recording={@recording}
    />
    """
  end

  def stage(%{view: %View{state: :correct}} = assigns) do
    ~H"""
    <section id="result" class={card_class()}>
      <.chip kind={:correct} />
      <.answer_line form={@view.answer} />
      <.you_said view={@view} />
    </section>
    <.example_list examples={@view.examples} heading={gettext("Other ways to say it")} />
    <div class="flex-1" />
    <.notices error={@error} />
    <.primary_action event="advance" label={gettext("Next")} />
    """
  end

  def stage(%{view: %View{state: :answer}} = assigns) do
    assigns = assign(assigns, :diff, DrillText.diff(assigns.view.you, assigns.view.answer.text))

    ~H"""
    <section id="result" class={card_class()}>
      <span class={kind_class()}>{gettext("A good answer")}</span>
      <.answer_diff :if={match?({:ok, _}, @diff)} diff={@diff} view={@view} />
      <div :if={@diff == :unrelated} class="flex flex-col gap-space-2">
        <.answer_line form={@view.answer} />
        <.you_said view={@view} show_marks />
      </div>
      <.open_cards view={@view} />
    </section>
    <.rule_row :for={rule <- @view.rules} rule={rule} />
    <.example_list examples={@view.examples} heading={gettext("Other ways to say it")} />
    <div class="flex-1" />
    <.notices error={@error} />
    <.primary_action event="advance" label={gettext("Say it out loud")} icon="hero-microphone" />
    """
  end

  def stage(%{view: %View{state: state}} = assigns)
      when state in [:not_understood, :not_recognized_again] do
    ~H"""
    <section id="result" class={card_class()}>
      <.chip kind={if @view.state == :not_understood, do: :not_understood, else: :not_recognized} />
      <p :if={@view.state == :not_understood} class="text-title font-normal">
        {gettext("The app couldn't make this one out.")}
      </p>
      <p :if={@view.unchecked} id="unchecked" class="text-title font-normal">
        {unchecked_message(@view.unchecked)}
      </p>
      <p class={muted_class()}>{gettext("It doesn't count, and it comes back tomorrow.")}</p>
    </section>
    <.example_list examples={@view.examples} heading={good_answers_heading(@view)} />
    <div class="flex-1" />
    <.notices error={@error} />
    <.primary_action event="advance" label={gettext("Say one out loud")} icon="hero-microphone" />
    """
  end

  def stage(%{view: %View{state: :training}} = assigns) do
    ~H"""
    <section id="result" class={card_class()}>
      <span class={kind_class()}>
        {if @view.answer, do: gettext("Say it out loud"), else: gettext("Say one out loud")}
      </span>
      <.answer_line :if={@view.answer} form={@view.answer} />
      <p class={muted_class()}>{gettext("This is practice and doesn't count.")}</p>
    </section>
    <.example_list
      examples={@view.examples}
      heading={
        if @view.answer, do: gettext("Other ways to say it"), else: good_answers_heading(@view)
      }
    />
    <div class="flex-1" />
    <.notices error={@error} judge_warning={@judge_warning} />
    <.recorder
      input_mode={@input_mode}
      connected={@connected}
      form_key={@form_key}
      recording={@recording}
    />
    """
  end

  @doc "O fim da fila. O esboço leva a Today, que ainda não existe, e por isso a tela diz onde parou."
  attr :done, :integer, required: true
  attr :total, :integer, required: true

  def finished(assigns) do
    ~H"""
    <section id="finished" class={card_class()}>
      <h1 class="text-title">{gettext("That's all for today.")}</h1>
      <p class={muted_class()}>
        {gettext("%{done} of %{total} items done.", done: @done, total: @total)}
      </p>
    </section>
    <div class="flex-1" />
    <.link href={~p"/"} class={primary_class()}>{gettext("Today")}</.link>
    """
  end

  @doc "Sem pacote carregado: não há o que praticar."
  def no_pack(assigns) do
    ~H"""
    <section id="no-pack" role="alert" class={card_class()}>
      <p class="text-title font-normal">
        {gettext("No content is loaded yet. Load the content pack first.")}
      </p>
    </section>
    """
  end

  @doc "A barra de progresso. O link para Today só aparece na pista, como nos esboços."
  attr :done, :integer, required: true
  attr :total, :integer, required: true
  attr :today_link, :boolean, default: false

  def progress(assigns) do
    ~H"""
    <header class="flex min-h-touch items-center justify-between gap-space-3">
      <.link
        :if={@today_link}
        href={~p"/"}
        class="flex min-h-touch items-center text-body-sm font-medium"
      >
        {gettext("Today")}
      </.link>
      <div class="ml-auto flex items-center gap-space-2">
        <progress
          id="drill-progress"
          class="progress progress-primary h-1.5 w-[120px] md:w-[200px]"
          value={@done}
          max={max(@total, 1)}
        />
        <span class={muted_class()}>{@done} / {@total}</span>
      </div>
    </header>
    """
  end

  @doc """
  A barra lateral, só de complemento (docs/07, item 58; DS, SidePanel). Na pista e no passo 1, só o tema,
  para não entregar a resposta. Depois, a ficha, as frases do tema e, no passo 3, o cartão de feedback.
  Abrir qualquer coisa aqui não conta como apoio usado.
  """
  attr :theme, :string, required: true
  attr :side, :map, required: true

  def side_content(assigns) do
    ~H"""
    <div class="flex flex-col gap-space-4">
      <div :if={@side.rich == false} class="flex flex-col gap-space-2 pt-space-4">
        <span class={kind_class()}>{gettext("Theme")}</span>
        <span id="side-theme" class="text-body">{theme_label(@theme)}</span>
      </div>
      <.feedback_card
        :if={@side.pages != []}
        pages={@side.pages}
        page={@side.page}
      />
      <section :if={@side.card} id="side-card" class={card_class("p-space-4")}>
        <span class={kind_class()}>{gettext("How it sounds")}</span>
        <.contraction_card card={@side.card} compact />
        <div :if={length(@side.cards) > 1} class="flex flex-wrap gap-space-3">
          <.link
            :for={contraction <- @side.cards}
            phx-click="side_card"
            phx-value-contraction={contraction}
            class={link_class()}
          >
            {contraction}
          </.link>
        </div>
      </section>
      <section :if={@side.practiced != []} id="side-practiced" class={card_class("p-space-4")}>
        <span class={kind_class()}>{gettext("Also useful in this theme")}</span>
        <p :for={text <- @side.practiced} class="text-body">{text}</p>
      </section>
    </div>
    """
  end

  @doc "A ficha de contração, sem PT e sem áudio nesta entrega (docs/07, item 61)."
  attr :card, Card, required: true
  attr :compact, :boolean, default: false

  def contraction_card(%{compact: true} = assigns) do
    ~H"""
    <p class="text-title">
      {@card.contraction}
      <span class="text-body-sm text-base-muted">{Enum.join(@card.full, " / ")}</span>
    </p>
    <p class="text-ipa">{Enum.join(@card.ipa_us, " ")}</p>
    <p :if={@card.warnings_en != []} class="text-body-sm">{hd(@card.warnings_en)}</p>
    <p :if={@card.examples != []} class={muted_class()}>{hd(@card.examples)}</p>
    """
  end

  def contraction_card(assigns) do
    ~H"""
    <div class="flex items-baseline gap-space-2">
      <h2 class="text-title-lg">{@card.contraction}</h2>
      <span class={muted_class()}>
        {Enum.join(@card.full, " / ")}{card_register(@card)}
      </span>
    </div>
    <div class="grid grid-cols-[40px_minmax(0,1fr)] items-baseline gap-x-space-3 gap-y-space-1 rounded-box bg-base-200 p-space-4">
      <span class="text-caption text-base-muted">{gettext("US")}</span>
      <span class="text-ipa">{Enum.join(@card.ipa_us, " ")}</span>
      <span></span>
      <span class={muted_class()}>{@card.sounds_like}</span>
      <span class="text-caption text-base-muted">{gettext("UK")}</span>
      <span class="text-ipa">{Enum.join(@card.ipa_uk, " ")}</span>
      <span :if={@card.sounds_like_uk}></span>
      <span :if={@card.sounds_like_uk} class={muted_class()}>{@card.sounds_like_uk}</span>
    </div>
    <div :if={@card.warnings_en != []} class="flex flex-col gap-space-2">
      <span class={kind_class()}>{gettext("Watch out")}</span>
      <p :for={warning <- @card.warnings_en} class="text-body">{warning}</p>
    </div>
    <div :if={@card.examples != []} class="flex flex-col gap-space-2">
      <span class={kind_class()}>{gettext("Examples")}</span>
      <p :for={example <- @card.examples} class="text-body">{example}</p>
    </div>
    """
  end

  @doc "O rótulo de um tema do pacote. Um tema novo, sem rótulo ainda, aparece como está."
  @spec theme_label(String.t() | nil) :: String.t()
  def theme_label("routine_home"), do: gettext("Routine and home")
  def theme_label("work_interview"), do: gettext("Work and interviews")
  def theme_label("people_family"), do: gettext("People and family")
  def theme_label("food_weather_leisure"), do: gettext("Food, weather and leisure")
  def theme_label(nil), do: ""
  def theme_label(other), do: String.replace(other, "_", " ")

  # A pista: o kind e o prompt de cada tipo (DS, CueCard). Sem áudio nesta entrega.

  attr :view, View, required: true

  defp cue(assigns) do
    ~H"""
    <section id="cue" class={card_class()}>
      <span class={kind_class()}>{cue_kind(@view.type)}</span>
      <p class="text-prompt">{cue_text(@view.prompt)}</p>
      <span :if={@view.prompt[:cue]} class={muted_class()}>{@view.prompt[:cue]}</span>
    </section>
    """
  end

  defp cue_kind(:cue_pt), do: gettext("Say it in English")
  defp cue_kind(:transform), do: gettext("Change the sentence")
  defp cue_kind(:frame), do: gettext("Personal question")
  defp cue_kind(:chunk), do: gettext("What would you say?")

  defp cue_text(%{pt: text}), do: text
  defp cue_text(%{from: text}), do: text
  defp cue_text(%{question: text}), do: text
  defp cue_text(%{situation_pt: text}), do: text

  # O selo do resultado: sempre ícone e rótulo, além da cor (DS, ResultCard).

  attr :kind, :atom, required: true

  defp chip(assigns) do
    assigns = assign(assigns, chip_style(assigns.kind))

    ~H"""
    <span class={[
      "inline-flex w-fit items-center gap-space-1 rounded-field px-space-2 py-0.5 text-label",
      @class
    ]}>
      <.icon name={@icon} class="size-4" />{chip_label(@kind)}
    </span>
    """
  end

  defp chip_style(:correct),
    do: [class: "bg-result-correct text-success-content", icon: "hero-check"]

  defp chip_style(:self_corrected),
    do: [class: "bg-result-correct text-success-content", icon: "hero-check"]

  defp chip_style(:wrong), do: [class: "bg-result-wrong text-error-content", icon: "hero-x-mark"]

  defp chip_style(:not_recognized),
    do: [class: "bg-result-unrecognized text-warning-content", icon: "hero-question-mark-circle"]

  defp chip_style(:say_again),
    do: [class: "bg-result-repeat text-info-content", icon: "hero-arrow-path"]

  defp chip_style(:not_understood),
    do: [class: "bg-result-not-understood text-neutral-content", icon: "hero-speaker-x-mark"]

  defp chip_label(:correct), do: gettext("Correct")
  defp chip_label(:self_corrected), do: gettext("Self-corrected")
  defp chip_label(:wrong), do: gettext("Not quite")
  defp chip_label(:not_recognized), do: gettext("Form not recognized")
  defp chip_label(:say_again), do: gettext("Say it again")
  defp chip_label(:not_understood), do: gettext("Not understood")

  attr :view, View, required: true

  defp say_again(assigns) do
    ~H"""
    <section id="result" class={card_class()}>
      <.chip kind={:say_again} />
      <p class="text-title font-normal">{gettext("Sorry, could you say that again?")}</p>
      <p class={muted_class()}>
        {gettext("Request %{request} of %{limit}. This try doesn't count.",
          request: @view.repeat.request,
          limit: @view.repeat.limit
        )}
      </p>
    </section>
    """
  end

  # A dica: passo 1 e não reconhecida. Só a dica, sem bons exemplos (docs/03, "Fluxo de correção"). Só aqui
  # existe o botão PT nesta entrega (docs/07, item 61).
  #
  # A dica é o único estado com a fala que se abre no `mount`, quando a sessão perdida reabre. A fala e as
  # fichas que saem dela só são desenhadas com o LiveView conectado, como o campo: a primeira resposta, em HTML
  # puro, não passa por `FluencyLabWeb.LogPrivacy`, e um erro ao desenhá-la poderia levar a fala ao log.

  attr :view, View, required: true
  attr :pt, :map, default: nil
  attr :connected, :boolean, default: true

  defp hint_card(assigns) do
    ~H"""
    <section id="result" class={card_class()}>
      <.chip kind={hint_chip(@view)} />
      <.you_text :if={@connected} view={@view} class="text-title font-normal" />
      <p :if={@view.unchecked} id="unchecked" class="text-body">
        {unchecked_message(@view.unchecked)}
      </p>
      <p :if={hint_lead(@view.hint)} class={muted_class()}>{hint_lead(@view.hint)}</p>
      <.hint_body hint={@view.hint} />
      <p :if={@view.state == :not_recognized} class={muted_class()}>
        {gettext("This try doesn't count.")}
      </p>
      <.open_cards :if={@connected} view={@view} />
      <div class="flex items-center gap-space-2">
        <button
          id="pt-button"
          type="button"
          phx-click="toggle_pt"
          aria-expanded={to_string(pt_open?(@pt))}
          aria-label={gettext("Show in Portuguese")}
          class="relative rounded-field border border-current px-space-2 text-caption font-semibold after:absolute after:-inset-3 after:content-['']"
        >
          PT
        </button>
      </div>
      <div :if={pt_open?(@pt)} id="pt-text" lang="pt-BR" class="flex flex-col gap-space-1">
        <p :for={message <- pt_messages(@view)} class={muted_class()}>{message}</p>
        <p :for={rule <- @pt.rules} class={muted_class()}>{rule}</p>
      </div>
    </section>
    """
  end

  defp hint_chip(%View{state: :hint}), do: :wrong
  defp hint_chip(%View{state: :not_recognized}), do: :not_recognized

  attr :hint, :map, required: true

  defp hint_body(%{hint: %{kind: :reminders}} = assigns) do
    ~H"""
    <p :for={reminder <- @hint.reminders} class="text-body">{reminder}</p>
    """
  end

  defp hint_body(%{hint: %{kind: :first_words}} = assigns) do
    ~H"""
    <p class="text-body">{@hint.words}…</p>
    """
  end

  defp hint_body(%{hint: %{kind: :structure}} = assigns) do
    ~H"""
    <p :for={line <- @hint.structure} class="text-body">{line}</p>
    """
  end

  defp hint_lead(%{kind: :structure}), do: gettext("Try this structure:")
  defp hint_lead(%{kind: :first_words}), do: gettext("Try starting with:")
  defp hint_lead(%{kind: :reminders}), do: nil

  defp pt_open?(nil), do: false
  defp pt_open?(%{open: open}), do: open

  # A tradução das mensagens fixas que estão no cartão, com as mesmas chaves do Gettext.
  defp pt_messages(%View{} = view) do
    Gettext.with_locale(FluencyLabWeb.Gettext, "pt", fn -> fixed_messages(view) end)
  end

  defp fixed_messages(%View{state: :hint} = view), do: [chip_label(hint_chip(view))]

  defp fixed_messages(%View{state: :not_recognized} = view) do
    Enum.reject(
      [
        chip_label(hint_chip(view)),
        unchecked_message(view.unchecked),
        hint_lead(view.hint),
        gettext("This try doesn't count.")
      ],
      &is_nil/1
    )
  end

  # Por que a resposta não deu para conferir (docs/03, "Gravação"; textos aprovados pelo usuário).
  defp unchecked_message(:too_long),
    do: gettext("Too long to check. Answer in one or two sentences.")

  defp unchecked_message(:not_speech),
    do: gettext("We couldn't check that answer. Please try again.")

  defp unchecked_message(nil), do: nil

  # A autocorreção: o lembrete breve (work → works) não tem dado ainda (docs/10), e a tela só pede a repetição.

  attr :view, View, required: true

  defp self_corrected(assigns) do
    ~H"""
    <section id="result" class={card_class()}>
      <.chip kind={:self_corrected} />
      <.you_text view={@view} class="text-title font-normal" />
      <p class="text-body">{gettext("Now say the whole sentence, without stopping.")}</p>
    </section>
    """
  end

  # O que o usuário disse, com o trecho marcado e os links de contração.

  attr :view, View, required: true
  attr :class, :string, default: nil

  defp you_text(assigns) do
    ~H"""
    <p id="you" class={@class} phx-no-format><.rich text={@view.you} marked={@view.marked} contractions={@view.you_contractions} /></p>
    """
  end

  # "Você disse", abaixo da resposta, quando a fala é outra forma.

  attr :view, View, required: true
  attr :show_marks, :boolean, default: false

  defp you_said(assigns) do
    ~H"""
    <div
      :if={@show_marks or not same_as_answer?(@view)}
      class="flex flex-col gap-space-1"
    >
      <span class={kind_class()}>{gettext("You said")}</span>
      <.you_text view={@view} class="text-body" />
    </div>
    """
  end

  defp same_as_answer?(%View{answer: %{text: text}, you: you}),
    do: DrillText.same_words?(text, you)

  attr :text, :string, required: true
  attr :marked, :list, default: []
  attr :contractions, :list, default: []

  # O texto corrido usa `~H` sem heredoc e sem texto solto entre as tags, porque uma quebra de linha aqui viraria
  # espaço entre uma contração e a pontuação que vem depois dela.
  defp rich(assigns) do
    assigns =
      assign(
        assigns,
        :segments,
        DrillText.segments(assigns.text, assigns.marked, assigns.contractions)
      )

    ~H'<.segment :for={segment <- @segments} segment={segment} />'
  end

  attr :segment, :map, required: true

  defp segment(%{segment: %{card: nil, marked: false}} = assigns), do: ~H'{@segment.text}'

  defp segment(%{segment: %{card: nil}} = assigns) do
    ~H'<span data-marked class={mark_class()}>{@segment.text}</span>'
  end

  defp segment(assigns) do
    ~H'<.link
  phx-click="open_card"
  phx-value-contraction={@segment.card}
  class={[link_class(), @segment.marked && mark_class()]}
>{@segment.text}</.link>'
  end

  # A resposta destacada: a modelo, com a nota da nuance, se houver.

  attr :form, :map, required: true

  defp answer_line(assigns) do
    ~H"""
    <p id="answer" class="text-title" phx-no-format><.rich text={@form.text} contractions={@form.contractions} /></p>
    <p :if={@form.note} class={muted_class()}>{@form.note}</p>
    """
  end

  # O riscado e a troca do passo 3 (DS, AnswerReveal): só aqui, com a resposta já revelada.

  attr :diff, :any, required: true
  attr :view, View, required: true

  defp answer_diff(assigns) do
    assigns = assign(assigns, :changes, Enum.with_index(elem(assigns.diff, 1)))

    ~H"""
    <p id="answer-diff" class="text-title font-normal" phx-no-format><%= for {{kind, word}, index} <- @changes do %>{if index > 0, do: " "}<.change kind={kind} word={word} contractions={@view.answer.contractions} /><% end %></p>
    <p :if={@view.answer.note} class={muted_class()}>{@view.answer.note}</p>
    """
  end

  attr :kind, :atom, required: true
  attr :word, :string, required: true
  attr :contractions, :list, default: []

  defp change(%{kind: :del} = assigns) do
    ~H'<span data-strike class="text-base-muted line-through decoration-error decoration-2">{@word}</span>'
  end

  defp change(%{kind: :ins} = assigns) do
    ~H'<span data-fix class="font-semibold text-success"><.rich
  text={@word}
  contractions={@contractions}
/></span>'
  end

  defp change(assigns), do: ~H'<.rich text={@word} contractions={@contractions} />'

  # A ficha da regra ligada à P-CONTRACTIONS (docs/03, "No app"): a tela oferece, e só conta se abrir.

  attr :view, View, required: true

  defp open_cards(assigns) do
    ~H"""
    <div :if={@view.opens_cards != []} id="opens-cards" class="flex flex-wrap gap-space-3">
      <.link
        :for={contraction <- @view.opens_cards}
        phx-click="open_card"
        phx-value-contraction={contraction}
        class={link_class()}
      >
        {gettext("Open the %{contraction} card", contraction: contraction)}
      </.link>
    </div>
    """
  end

  # A regra curta do passo 3, com a regra inteira ao abrir.

  attr :rule, :map, required: true

  defp rule_row(assigns) do
    ~H"""
    <details class="group border-b border-base-300">
      <summary class="flex min-h-14 cursor-pointer list-none items-center justify-between gap-space-3 py-space-2">
        <span class="flex flex-col">
          <span class="text-body font-medium">{@rule.title}</span>
          <span class={muted_class()}>{@rule.reminder}</span>
        </span>
        <.icon name="hero-chevron-right" class="size-4 flex-none group-open:rotate-90" />
      </summary>
      <p class="pb-space-3 text-body">{@rule.rule_en}</p>
    </details>
    """
  end

  # Os bons exemplos: sempre com o rótulo de registro, e o resto em "N more ways" (DS, ExampleList).

  attr :examples, :list, required: true
  attr :heading, :string, required: true

  defp example_list(assigns) do
    {shown, more} = Enum.split(assigns.examples, @examples_shown)
    assigns = assign(assigns, shown: shown, more: more)

    ~H"""
    <section :if={@examples != []} id="examples" class="flex flex-col gap-space-2">
      <span class={kind_class()}>{@heading}</span>
      <.example :for={form <- @shown} form={form} />
      <details :if={@more != []} class="group">
        <summary class="flex min-h-touch cursor-pointer list-none items-center justify-between text-body-sm font-medium">
          {ngettext("%{count} more way", "%{count} more ways", length(@more))}
          <.icon name="hero-chevron-right" class="size-4 group-open:rotate-90" />
        </summary>
        <.example :for={form <- @more} form={form} />
      </details>
    </section>
    """
  end

  attr :form, :map, required: true

  defp example(assigns) do
    ~H"""
    <div class="flex flex-col items-start border-b border-base-300 py-space-2" data-example>
      <p class="text-body"><.rich text={@form.text} contractions={@form.contractions} /></p>
      <.register register={@form.register} />
      <p :if={@form.note} class="mt-space-1 text-label font-normal text-base-muted">{@form.note}</p>
    </div>
    """
  end

  attr :register, :atom, required: true

  defp register(assigns) do
    ~H"""
    <button
      type="button"
      class="group/register relative cursor-help text-caption text-base-muted underline decoration-dotted underline-offset-2 after:absolute after:-inset-x-2 after:-inset-y-3.5 after:content-['']"
    >
      {register_label(@register)}
      <span
        role="tooltip"
        class="absolute bottom-[calc(100%+6px)] left-0 z-10 hidden w-60 max-w-[70vw] rounded-field bg-base-300 px-space-3 py-space-2 text-left text-label font-normal text-base-content group-hover/register:block group-focus/register:block"
      >
        {register_criterion(@register)}
      </span>
    </button>
    """
  end

  defp register_label(:neutral), do: gettext("Neutral")
  defp register_label(:informal), do: gettext("Informal")
  defp register_label(:formal), do: gettext("Formal")

  defp register_criterion(:neutral), do: gettext("Neutral: fits almost any situation.")

  defp register_criterion(:informal),
    do: gettext("Informal: for friends and relaxed conversation.")

  defp register_criterion(:formal), do: gettext("Formal: for meetings and interviews.")

  defp card_register(%Card{register: "informal"}), do: " · " <> gettext("Informal")
  defp card_register(%Card{register: "nonstandard"}), do: " · " <> gettext("Nonstandard")
  defp card_register(%Card{}), do: ""

  defp good_answers_heading(%View{prompt: %{question: question}}) do
    gettext("Good answers to %{question}", question: question)
  end

  defp good_answers_heading(%View{}), do: gettext("Good answers")

  # O cartão de feedback da barra lateral, em páginas (DS, FeedbackCard): pares do campo `wrong` da regra.

  attr :pages, :list, required: true
  attr :page, :integer, required: true

  defp feedback_card(assigns) do
    assigns = assign(assigns, :current, Enum.at(assigns.pages, assigns.page))

    ~H"""
    <section id="side-feedback" class={card_class("p-space-4")}>
      <span class="text-title">{gettext("Feedback")}</span>
      <.pair pair={@current} />
      <div class="flex flex-col gap-space-1">
        <span class="text-label text-base-muted">{@current.title}</span>
        <p class="text-body">{@current.reminder}</p>
      </div>
      <div :if={length(@pages) > 1} class="flex items-center justify-between">
        <span class={muted_class()}>
          {gettext("%{page} of %{total}", page: @page + 1, total: length(@pages))}
        </span>
        <div class="flex gap-space-2">
          <button
            type="button"
            phx-click="feedback_page"
            phx-value-to={@page - 1}
            disabled={@page == 0}
            aria-label={gettext("Previous")}
            class="btn btn-outline size-touch p-0"
          >
            <.icon name="hero-chevron-left" />
          </button>
          <button
            type="button"
            phx-click="feedback_page"
            phx-value-to={@page + 1}
            disabled={@page == length(@pages) - 1}
            aria-label={gettext("Next")}
            class="btn btn-outline size-touch p-0"
          >
            <.icon name="hero-chevron-right" />
          </button>
        </div>
      </div>
    </section>
    """
  end

  attr :pair, :map, required: true

  defp pair(assigns) do
    changes =
      case DrillText.diff(assigns.pair.wrong, assigns.pair.right) do
        {:ok, changes} -> changes
        :unrelated -> nil
      end

    assigns =
      assign(assigns,
        wrong: pair_words(changes, :ins, :del, mark_class(), assigns.pair.wrong),
        right: pair_words(changes, :del, :ins, "font-semibold text-success", assigns.pair.right)
      )

    ~H"""
    <div class="flex flex-col gap-space-1">
      <span class="text-label text-base-muted">{gettext("Sentence")}</span>
      <p class="text-body" phx-no-format><.words words={@wrong} /></p>
    </div>
    <div class="flex flex-col gap-space-1">
      <span class="text-label text-base-muted">{gettext("Corrected")}</span>
      <p class="text-body" phx-no-format><.words words={@right} /></p>
    </div>
    """
  end

  # As palavras de um dos lados do par, com a mudança destacada. Sem relação entre as duas, a frase inteira.
  defp pair_words(nil, _skip, _mark, _class, text), do: [{text, nil}]

  defp pair_words(changes, skip, mark, class, _text) do
    for {kind, word} <- changes, kind != skip, do: {word, kind == mark && class}
  end

  attr :words, :list, required: true

  defp words(assigns) do
    assigns = assign(assigns, :indexed, Enum.with_index(assigns.words))

    ~H'<%= for {{word, class}, index} <- @indexed do %>
  {if index > 0, do: " "}<span class={class}>{word}</span>
<% end %>'
  end

  @doc "Os avisos acima da gravação: o erro do último envio e, antes de gravar, o estado do Judge."
  attr :error, :string, default: nil
  attr :judge_warning, :string, default: nil

  def notices(assigns) do
    ~H"""
    <div :if={@error} id="drill-error" role="alert" class={notice_class()}>
      <.icon name="hero-exclamation-triangle" class="size-5 flex-none" />
      <span>{@error}</span>
    </div>
    <div :if={@judge_warning && !@error} id="judge-warning" role="alert" class={notice_class()}>
      <.icon name="hero-exclamation-triangle" class="size-5 flex-none" />
      <span class="flex-1">{@judge_warning}</span>
      <button type="button" phx-click="recheck_judge" class="btn btn-outline btn-sm min-h-touch">
        {gettext("Check again")}
      </button>
    </div>
    """
  end

  # A entrada: a gravação, com o Speech real, ou um campo de texto, só com o Speech falso, e nada que finja
  # funcionar sem eles.
  #
  # As duas só existem com o LiveView conectado. Na primeira resposta, em HTML puro, ainda sem o JavaScript, um
  # Enter no campo faria um GET nativo, com o texto na URL e, portanto, no histórico e nos logs, e o gravador
  # não teria como enviar.
  #
  # Sem phx-change no campo: nada sai do navegador antes do Send, e a recuperação de formulário na reconexão
  # não reenvia o texto digitado.

  attr :input_mode, :atom, required: true
  attr :connected, :boolean, required: true
  attr :form_key, :integer, required: true
  attr :recording, :map, default: nil

  defp recorder(%{input_mode: :none} = assigns) do
    ~H"""
    <div id="no-speech" role="alert" class={notice_class()}>
      <.icon name="hero-exclamation-triangle" class="size-5 flex-none" />
      <span>{gettext("Speech isn't set up in this installation, so nothing can be judged here.")}</span>
    </div>
    """
  end

  defp recorder(%{connected: false} = assigns) do
    ~H"""
    <div class="min-h-32 pb-space-5" />
    """
  end

  defp recorder(%{input_mode: :audio} = assigns) do
    ~H"""
    <.audio_recorder recording={@recording} />
    """
  end

  defp recorder(assigns) do
    ~H"""
    <form
      id={"answer-form-#{@form_key}"}
      phx-submit="submit"
      phx-auto-recover="ignore"
      autocomplete="off"
      class="flex flex-col gap-space-3 pb-space-5"
    >
      <label class="input min-h-14 w-full">
        <span class="sr-only">{gettext("Your answer")}</span>
        <input
          id="answer-input"
          type="text"
          name="answer"
          autocomplete="off"
          autocapitalize="off"
          spellcheck="false"
          placeholder={gettext("Your answer")}
          phx-mounted={JS.focus()}
        />
      </label>
      <p class="text-caption text-base-muted">
        {gettext("Typing exists only in development. a|b makes the two transcriptions differ.")}
      </p>
      <div class="flex flex-wrap gap-space-2">
        <button
          id="discard-button"
          type="button"
          phx-click="discard"
          class="btn btn-outline min-h-14 flex-1 basis-24"
        >
          <.icon name="hero-trash" class="size-5" />{gettext("Try again")}
        </button>
        <button
          id="send-button"
          type="submit"
          phx-disable-with={gettext("Sending…")}
          class="btn btn-primary min-h-14 flex-1 basis-24"
        >
          <.icon name="hero-paper-airplane" class="size-5" />{gettext("Send")}
        </button>
      </div>
    </form>
    """
  end

  @doc """
  A gravação (docs/03, "Gravação"; DS, RecordButton), no drill e no benchmark: um toque começa, outro termina,
  e depois Listen, Try again ou Send. Quem grava, mostra o estado e envia é o gancho `Recorder`
  (`assets/js/recorder.js`), pelo upload `:audio` (`FluencyLabWeb.AudioUpload`). Os textos ficam todos aqui, e
  o gancho só mostra e esconde: `data-show` diz em que estados um elemento aparece, e `data-error`, qual erro
  do aparelho ele explica.

  O gancho tem `phx-update="ignore"`, então o servidor não mexe no que ele mostra. O id sai de `key`, que a
  tela escolhe: o mesmo numa reconexão, que assim mantém o gancho e a gravação ainda não enviada, e outro
  quando a tela anda, para montar outro gancho do zero. O formulário do upload e a barra do envio ficam fora
  dele, porque o servidor os atualiza durante o envio.
  """
  attr :recording, :map,
    required: true,
    doc:
      "`%{upload, limit_ms, countdown_ms, key, progress}`, de `FluencyLabWeb.AudioUpload.recording/3`: o " <>
        "upload `:audio`, os limites, o id do gravador e o progresso do envio (`nil`, de 0 a 100 ou `:checking`)."

  attr :progress_label, :string,
    default: nil,
    doc: "O nome da barra do envio para o leitor de tela. Sem ele, \"Checking your answer…\"."

  def audio_recorder(assigns) do
    ~H"""
    <div class="flex flex-col gap-space-3 pb-space-5">
      <form id="audio-upload" phx-change="check_audio" phx-submit="check_audio" class="hidden">
        <.live_file_input upload={@recording.upload} />
      </form>
      <div
        id={"recorder-#{@recording.key}"}
        phx-hook="Recorder"
        phx-update="ignore"
        data-limit-ms={@recording.limit_ms}
        data-countdown-ms={@recording.countdown_ms}
        class="flex flex-col items-center gap-space-3"
      >
        <div data-show="idle starting" class="flex flex-col items-center gap-space-2">
          <button
            type="button"
            data-action="record"
            aria-label={gettext("Start recording")}
            class={record_class()}
          >
            <.icon name="hero-microphone" class="size-8" />
          </button>
          <span class={muted_class()}>{gettext("Tap to record")}</span>
        </div>
        <div data-show="recording" hidden class="flex flex-col items-center gap-space-2">
          <span data-elapsed class="text-title tabular-nums">0:00</span>
          <button
            type="button"
            data-action="stop"
            aria-label={gettext("Stop recording")}
            class={[record_class(), "m-space-2 outline-4 outline-offset-4 outline-primary"]}
          >
            <span data-stop-icon class="flex"><.icon name="hero-stop" class="size-8" /></span>
            <span data-countdown hidden class="text-title-lg tabular-nums"></span>
          </button>
          <span class={muted_class()}>{gettext("Tap to stop")}</span>
        </div>
        <div data-show="review sending" hidden class="flex w-full flex-col gap-space-3">
          <span
            data-recorded
            data-template={gettext("%{time} recorded", time: "%{time}")}
            class={[muted_class(), "text-center"]}
          ></span>
          <p data-limit-note hidden class={[muted_class(), "text-center"]}>
            {gettext("The recording stopped at the 1-minute limit.")}
          </p>
          <div class="flex flex-wrap gap-space-2">
            <button
              type="button"
              data-action="listen"
              aria-pressed="false"
              class="btn btn-outline min-h-14 flex-1 basis-24"
            >
              <.icon name="hero-play" class="size-5" />{gettext("Listen")}
            </button>
            <button
              type="button"
              data-action="discard"
              class="btn btn-outline min-h-14 flex-1 basis-24"
            >
              <.icon name="hero-trash" class="size-5" />{gettext("Try again")}
            </button>
            <button
              type="button"
              data-action="send"
              class="btn btn-primary min-h-14 flex-1 basis-24"
            >
              <.icon name="hero-paper-airplane" class="size-5" />
              <span data-show="review">{gettext("Send")}</span>
              <span data-show="sending" hidden>{gettext("Sending…")}</span>
            </button>
          </div>
        </div>
        <p
          :for={{error, message} <- recorder_errors()}
          data-error={error}
          role="alert"
          hidden
          class={[notice_class(), "w-full"]}
        >
          <.icon name="hero-exclamation-triangle" class="size-5 flex-none" />
          <span>{message}</span>
        </p>
      </div>
      <%!-- O envio: o upload, com o valor, e depois sem número, até o resultado (DS, DrillProgress). --%>
      <progress
        :if={@recording.progress}
        id="send-progress"
        class="progress progress-primary h-1.5 w-full"
        value={if @recording.progress != :checking, do: @recording.progress}
        max="100"
        aria-label={@progress_label || gettext("Checking your answer…")}
      />
    </div>
    """
  end

  # Os erros que só o aparelho vê, antes de qualquer envio. As chaves são as de `assets/js/recorder.js`.
  defp recorder_errors do
    [
      insecure:
        gettext("The microphone only works over HTTPS or on this computer, at 127.0.0.1."),
      denied:
        gettext(
          "Microphone access is blocked. Allow it in the browser's site settings and try again."
        ),
      no_device: gettext("No microphone was found."),
      busy: gettext("The microphone couldn't start. Another app may be using it."),
      unsupported: gettext("This browser can't record here. Use an up-to-date Google Chrome."),
      empty: gettext("Nothing was recorded. Try again."),
      silent: gettext("No sound was captured. Check that the microphone isn't muted."),
      encode: gettext("This recording couldn't be prepared. Send it again or record it again.")
    ]
  end

  attr :event, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, default: nil

  defp primary_action(assigns) do
    ~H"""
    <button id="primary-action" type="button" phx-click={@event} class={primary_class()}>
      <.icon :if={@icon} name={@icon} class="size-5" />{@label}
    </button>
    """
  end

  defp card_class(padding \\ "p-space-4 md:p-space-5") do
    ["flex flex-col items-start gap-space-2 rounded-box bg-base-200", padding]
  end

  defp kind_class, do: @kind
  defp muted_class, do: @muted
  defp primary_class, do: "btn btn-primary min-h-14 w-full text-body font-semibold"

  # O botão grande de gravar (DS, RecordButton): no alcance do polegar, sem a cor de erro ao gravar.
  defp record_class do
    "flex size-record items-center justify-center rounded-full bg-primary text-primary-content disabled:opacity-60"
  end

  defp link_class, do: "text-secondary underline decoration-dotted underline-offset-[3px]"

  defp notice_class,
    do: "flex items-center gap-space-2 rounded-field bg-base-300 p-space-3 text-body-sm"

  defp mark_class do
    "font-semibold underline decoration-error decoration-[3px] underline-offset-4"
  end
end
