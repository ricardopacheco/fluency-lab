defmodule FluencyLabWeb.DrillLive do
  @moduledoc """
  A tela do drill. O fluxo fica em `FluencyLab.Drills`, e aqui só se escolhe o que mostrar e a mensagem de
  cada erro. Fora de `Drills`, chama duas funções de leitura do `Content`: `judge_status/0`, o aviso antes de
  gravar, e `get_card/1`, as fichas da barra lateral, que não contam como apoio (docs/03, "Estatísticas").

  ## A sessão perdida

  O `mount` sempre pede o item a `Drills.next_session/1`. Reload e reconexão caem no mesmo caminho e reabrem na
  dica, sem gravar nada (docs/03, "Sessão perdida na dica").

  ## A sessão desatualizada

  Uma carga no meio (`{:pack_changed, _}`), o dia que virou ou outra aba que gravou no mesmo item
  (`{:stale_session, _}`) não gravam nada: a tela avisa brevemente e pede o próximo a `Drills.next_session/1`.

  ## A fala do usuário

  A sessão e a visão ficam em *assigns* e já se escondem num `inspect`. O texto digitado só passa pelo evento
  `submit` e nunca vira *assign*. A fala da dica reaberta só é desenhada com o LiveView conectado, como o
  campo. O que o Phoenix registraria está coberto por `filter_parameters` (`config/config.exs`) e por
  `FluencyLabWeb.LogPrivacy`, e os testes estão em `test/fluency_lab_web/live/drill_privacy_test.exs`.
  """
  use FluencyLabWeb, :live_view

  import FluencyLabWeb.DrillComponents

  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLabWeb.DrillText

  require Logger

  # Quanto o aviso breve fica na tela (estimativa do agente; DS, Toast: "some sozinho").
  @toast_ms 4_000

  # Os estados que já mostraram a resposta: só neles a barra lateral tem mais do que o tema (docs/07, item 58).
  @rich_side [:correct, :answer, :not_understood, :not_recognized_again, :training]

  @only_theme %{rich: false, card: nil, cards: [], pages: [], page: 0, practiced: []}

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(
        page_title: gettext("Drill"),
        input_mode: Drills.input_mode(),
        form_key: 0,
        toast: nil,
        judge_warning: nil
      )
      |> load_next()

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex min-h-dvh justify-center gap-space-7 bg-base-100 p-space-4 text-base-content md:p-space-5 lg:p-space-6">
      <main class="flex w-full max-w-reading flex-col gap-space-4 lg:gap-space-5">
        <.drill_main {assigns} />
        <button
          :if={@screen == :drill and @side.rich}
          id="panel-button"
          type="button"
          phx-click="open_panel"
          class="btn btn-outline hidden min-h-touch md:flex lg:hidden"
        >
          {gettext("More about this")}
        </button>
      </main>
      <aside
        :if={@screen == :drill}
        id="side-column"
        aria-label={gettext("More about this")}
        class="hidden w-side flex-none flex-col gap-space-4 border-l border-base-300 pl-space-6 lg:flex"
      >
        <.side_content theme={@view.theme} side={@side} />
      </aside>
    </div>

    <div
      :if={@screen == :drill and @panel_open}
      id="side-panel"
      class="fixed inset-0 z-40 hidden justify-end bg-base-content/50 md:flex lg:hidden"
    >
      <aside
        aria-label={gettext("More about this")}
        phx-click-away="close_panel"
        class="flex h-full w-[400px] flex-col gap-space-4 overflow-y-auto bg-base-100 p-space-5"
      >
        <div class="flex min-h-touch items-center justify-between">
          <span class="text-title">{gettext("More about this")}</span>
          <button type="button" phx-click="close_panel" class="min-h-touch text-body-sm font-medium">
            {gettext("Close")}
          </button>
        </div>
        <.side_content theme={@view.theme} side={@side} />
      </aside>
    </div>

    <div
      :if={@card}
      id="card-sheet"
      role="dialog"
      aria-modal="true"
      class="modal modal-open modal-bottom md:modal-middle"
    >
      <article class="modal-box flex max-w-reading flex-col gap-space-4 bg-base-100">
        <.contraction_card card={@card} />
        <button
          id="close-card"
          type="button"
          phx-click="close_card"
          class="btn btn-outline min-h-touch"
        >
          {gettext("Close")}
        </button>
      </article>
    </div>

    <div :if={@toast} id="drill-toast" role="status" class="toast toast-center z-50">
      <div class="rounded-field bg-base-300 px-space-3 py-space-2 text-body-sm text-base-content">
        {@toast}
      </div>
    </div>

    <Layouts.flash_group flash={@flash} />
    """
  end

  defp drill_main(%{screen: :no_pack} = assigns) do
    ~H"""
    <.no_pack />
    """
  end

  defp drill_main(%{screen: :finished} = assigns) do
    ~H"""
    <.progress done={@progress.done} total={@progress.total} />
    <.finished done={@progress.done} total={@progress.total} />
    """
  end

  defp drill_main(assigns) do
    ~H"""
    <.progress done={@progress.done} total={@progress.total} today_link={@view.state == :prompt} />
    <.stage
      view={@view}
      input_mode={@input_mode}
      connected={connected?(@socket)}
      form_key={@form_key}
      pt={@pt}
      error={@error}
      judge_warning={@judge_warning}
    />
    """
  end

  @impl true
  # O fim da fila ou a falta de pacote não têm sessão: um evento atrasado de outra tela não faz nada.
  def handle_event(_event, _params, %{assigns: %{session: nil}} = socket) do
    {:noreply, socket}
  end

  def handle_event("submit", %{"answer" => text}, socket) do
    case Drills.submit(socket.assigns.session, {:typed, text}) do
      {:ok, session} ->
        {:noreply, socket |> assign(judge_warning: nil) |> show_step(session)}

      {:error, {:pack_changed, _versions}} ->
        message = gettext("The content was updated, so the drill moved on.")
        {:noreply, socket |> show_toast(message) |> load_next()}

      {:error, {:stale_session, why}} ->
        {:noreply, socket |> show_toast(stale_message(why)) |> load_next()}

      {:error, reason} ->
        {:noreply, assign(socket, :error, error_message(reason))}
    end
  end

  def handle_event("discard", _params, socket) do
    case Drills.discard(socket.assigns.session) do
      {:ok, _session} ->
        {:noreply, socket |> assign(error: nil) |> clear_input()}

      {:error, reason} ->
        {:noreply, assign(socket, :error, error_message(reason))}
    end
  end

  def handle_event("advance", _params, socket) do
    case Drills.advance(socket.assigns.session) do
      {:ok, session} -> {:noreply, show_step(socket, session)}
      {:error, reason} -> {:noreply, assign(socket, :error, error_message(reason))}
    end
  end

  # O PT conta uma vez por dica: fechar e abrir de novo não é outro apoio.
  def handle_event("toggle_pt", _params, %{assigns: %{pt: %{open: open} = pt}} = socket) do
    {:noreply, assign(socket, :pt, %{pt | open: not open})}
  end

  def handle_event("toggle_pt", _params, socket) do
    case Drills.open_pt(socket.assigns.session) do
      {:ok, rules} -> {:noreply, assign(socket, :pt, %{rules: rules, open: true})}
      {:error, reason} -> {:noreply, assign(socket, :error, error_message(reason))}
    end
  end

  def handle_event("open_card", %{"contraction" => contraction}, socket) do
    case Drills.open_card(socket.assigns.session, contraction) do
      {:ok, card} -> {:noreply, assign(socket, :card, card)}
      {:error, reason} -> {:noreply, assign(socket, :error, error_message(reason))}
    end
  end

  def handle_event("close_card", _params, socket) do
    {:noreply, assign(socket, :card, nil)}
  end

  # A barra lateral lê direto do Content, e por isso não conta (docs/03, "Estatísticas").
  def handle_event("side_card", %{"contraction" => contraction}, socket) do
    side = socket.assigns.side
    {:noreply, assign(socket, :side, %{side | card: Content.get_card(contraction)})}
  end

  def handle_event("feedback_page", %{"to" => to}, socket) do
    side = socket.assigns.side
    page = to |> String.to_integer() |> max(0) |> min(max(length(side.pages) - 1, 0))
    {:noreply, assign(socket, :side, %{side | page: page})}
  end

  def handle_event("open_panel", _params, socket) do
    {:noreply, assign(socket, :panel_open, true)}
  end

  def handle_event("close_panel", _params, socket) do
    {:noreply, assign(socket, :panel_open, false)}
  end

  def handle_event("recheck_judge", _params, socket) do
    {:noreply, check_judge(socket)}
  end

  @impl true
  def handle_info(:clear_toast, socket) do
    {:noreply, assign(socket, :toast, nil)}
  end

  # O próximo passo. `:done` não tem tela própria: o item acabou, e o drill segue para o próximo, com o aviso
  # breve, se houver (docs/03, "Nova tentativa que não dá para julgar"; FlowDrill, "Próximo item").
  defp show_step(socket, %Session{state: :done} = session) do
    case Drills.view(session).notice do
      :could_not_judge ->
        socket |> show_toast(gettext("Saved for your next review.")) |> load_next()

      nil ->
        load_next(socket)
    end
  end

  defp show_step(socket, %Session{} = session), do: put_session(socket, session)

  defp load_next(socket) do
    case Drills.next_session() do
      {:ok, session} ->
        socket |> put_session(session) |> check_judge()

      :finished ->
        socket
        |> assign(screen: :finished, session: nil, view: nil)
        |> clear_item()
        |> put_progress()

      {:error, :no_pack} ->
        socket
        |> assign(screen: :no_pack, session: nil, view: nil)
        |> clear_item()
        |> put_progress()
    end
  end

  defp put_session(socket, session) do
    view = Drills.view(session)

    socket
    |> assign(screen: :drill, session: session, view: view)
    |> clear_item()
    |> assign(:side, side(session, view))
    |> put_progress()
    |> clear_input()
  end

  defp clear_item(socket) do
    assign(socket,
      pt: nil,
      card: nil,
      error: nil,
      panel_open: false,
      side: @only_theme
    )
  end

  defp put_progress(socket) do
    assign(socket, :progress, Map.take(Drills.queue(), [:done, :total]))
  end

  # Um id novo no formulário: o navegador troca o campo, e o texto antigo some.
  defp clear_input(socket), do: update(socket, :form_key, &(&1 + 1))

  defp show_toast(socket, message) do
    if connected?(socket), do: Process.send_after(self(), :clear_toast, @toast_ms)
    assign(socket, :toast, message)
  end

  defp side(session, %{state: state} = view) when state in @rich_side do
    cards = view_contractions(view)

    %{
      rich: true,
      cards: cards,
      card: cards |> List.first() |> side_card(),
      pages: feedback_pages(view),
      page: 0,
      practiced: Drills.practiced_in_theme(session)
    }
  end

  defp side(_session, _view), do: @only_theme

  defp side_card(nil), do: nil
  defp side_card(contraction), do: Content.get_card(contraction)

  defp view_contractions(view) do
    answer = if view.answer, do: view.answer.contractions, else: []

    Enum.uniq(answer ++ Enum.flat_map(view.examples, & &1.contractions))
  end

  # Os pares de erro das regras do passo 3, sem a frase da tentativa atual (DS, FeedbackCard).
  defp feedback_pages(view) do
    for rule <- view.rules,
        %{"wrong" => wrong, "right" => right} <- rule.wrong,
        not DrillText.same_words?(wrong, view.you) do
      %{wrong: wrong, right: right, title: rule.title, reminder: rule.reminder}
    end
  end

  # O aviso antes de gravar. Só com o LiveView conectado: uma resposta em HTML puro não precisa esperar o Judge.
  defp check_judge(%{assigns: %{input_mode: :typed}} = socket) do
    if connected?(socket) do
      case Content.judge_status() do
        {:ok, _version} -> assign(socket, :judge_warning, nil)
        {:error, reason} -> assign(socket, :judge_warning, judge_warning(reason))
      end
    else
      socket
    end
  end

  defp check_judge(socket), do: socket

  defp judge_warning({:unavailable, _reason}) do
    gettext("The judge isn't responding, so answers can't be judged right now.")
  end

  defp judge_warning({:no_pack, _problems}) do
    gettext("The judge has no content pack, so answers can't be judged right now.")
  end

  defp judge_warning({:different_pack, %{loaded: %{version: same}, judge: %{version: same}}}) do
    gettext(
      "The judge has other content under version %{version}, so answers can't be judged right now.",
      version: same
    )
  end

  defp judge_warning({:different_pack, %{loaded: loaded, judge: judge}}) do
    gettext(
      "The judge is on content version %{judge} and the app on %{loaded}, so answers can't be judged right now.",
      judge: judge.version,
      loaded: loaded && loaded.version
    )
  end

  defp judge_warning(:out_of_contract) do
    gettext("The judge sent an unexpected reply, so answers can't be judged right now.")
  end

  # A sessão desatualizada: nada foi gravado, e o drill segue pelo que está no banco agora.
  defp stale_message(:day_changed), do: gettext("A new day started, so the drill moved on.")

  defp stale_message(:item_changed),
    do: gettext("This item was answered on another screen, so the drill moved on.")

  # Cada erro tem a sua mensagem. Nenhum traz o texto digitado: só átomos e versões (`FluencyLab.Drills`).
  defp error_message({:judge, {:unavailable, _reason}}) do
    gettext("The judge isn't responding. Nothing was saved. You can try again.")
  end

  defp error_message({:judge, :no_pack}) do
    gettext("The judge has no content pack. Nothing was saved. You can try again.")
  end

  defp error_message({:judge, {:pack_mismatch, _versions}}) do
    gettext("The judge is on another content version. Nothing was saved. You can try again.")
  end

  defp error_message({:judge, _reason}) do
    gettext("The judge couldn't judge this answer. Nothing was saved. You can try again.")
  end

  defp error_message({:speech, :not_configured}) do
    gettext("Speech isn't set up in this installation, so nothing can be judged here.")
  end

  defp error_message({:speech, _reason}) do
    gettext("This answer couldn't be transcribed. Nothing was saved. You can try again.")
  end

  defp error_message({:record, _reason}) do
    gettext("This attempt couldn't be saved. Nothing was saved. You can try again.")
  end

  defp error_message({:invalid_event, state}) do
    Logger.warning("drill: event not valid in state #{state}")
    gettext("That isn't possible on this screen.")
  end

  defp error_message(:unknown_card), do: gettext("This card doesn't exist.")
  defp error_message(:no_feedback), do: gettext("That isn't possible on this screen.")

  defp error_message({:database, _message}),
    do: gettext("This couldn't be saved. You can try again.")

  defp error_message({:invalid, _fields}),
    do: gettext("This couldn't be saved. You can try again.")

  defp error_message(:unknown_attempt), do: gettext("This couldn't be saved. You can try again.")
end
