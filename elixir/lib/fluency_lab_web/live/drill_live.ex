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

  ## A gravação

  Com o `Speech` real (`input_mode` `:audio`), a resposta é a gravação (docs/07, item 62; docs/08, "A gravação
  no drill"). O gancho `Recorder` (`assets/js/recorder.js`) grava no aparelho e, só no *Send*, sobe o FLAC
  pelo upload `:audio`, uma vez. O *Try again* manda só o evento `discard`, sem áudio.

    * **O envio:** quando o upload termina, `handle_progress/3` lê o arquivo, e `FluencyLab.Audio.from_flac/1`
      confere o cabeçalho. O `Drills.submit/3` roda num processo à parte, no `FluencyLab.TaskSupervisor`,
      sem ligação com a tela: uma aba fechada no meio não interrompe a transação da tentativa e do áudio. A
      tela espera o resultado pelo `start_async/3`, que só aguarda esse processo.
    * **A barra de progresso:** mostra o upload, com o valor, e depois corre sem número até o resultado,
      porque a parte demorada é a transcrição.
    * **O id do gravador** sai de `Session.step_key/1`, do item e da última tentativa dele: uma reconexão,
      que monta a tela de novo, não perde a gravação ainda não enviada, e o id muda quando o drill anda.
    * **Num erro,** nada anda, e o evento `recorder:failed` devolve o gancho ao *Send*, com a gravação ainda
      no aparelho. A sessão desatualizada e a carga no meio também o mandam, porque o mesmo item pode voltar
      com o mesmo id.

  ## A fala do usuário

  A sessão e a visão ficam em *assigns* e já se escondem num `inspect`. O texto digitado só passa pelo evento
  `submit` e nunca vira *assign*, e o FLAC só passa por `handle_progress/3` e pelo processo do envio, que
  pega qualquer falha e a registra sem a mensagem nem os argumentos (`FluencyLabWeb.LogPrivacy`). A fala da
  dica reaberta só é desenhada com o LiveView conectado, como o campo. O que o Phoenix registraria está
  coberto por `filter_parameters` (`config/config.exs`) e por `FluencyLabWeb.LogPrivacy`, e os testes estão
  em `test/fluency_lab_web/live/drill_privacy_test.exs`.
  """
  use FluencyLabWeb, :live_view

  import FluencyLabWeb.DrillComponents

  alias FluencyLab.Audio
  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLabWeb.DrillText
  alias FluencyLabWeb.LogPrivacy

  require Logger

  # Quanto o aviso breve fica na tela (estimativa do agente; DS, Toast: "some sozinho").
  @toast_ms 4_000

  # A contagem regressiva nos últimos 10 s da gravação (docs/03, "Gravação"; os 10 s são estimativa do
  # Claude). O limite da gravação e o teto do upload ficam em `FluencyLab.Audio`.
  @countdown_ms 10_000

  # Os estados que já mostraram a resposta: só neles a barra lateral tem mais do que o tema (docs/07, item 58).
  @rich_side [:correct, :answer, :not_understood, :not_recognized_again, :training]

  @only_theme %{rich: false, card: nil, cards: [], pages: [], page: 0, practiced: []}

  @impl true
  def mount(_params, _session, socket) do
    input_mode = Drills.input_mode()

    socket =
      socket
      |> assign(
        page_title: gettext("Drill"),
        input_mode: input_mode,
        form_key: 0,
        checking: false,
        toast: nil,
        judge_warning: nil
      )
      |> allow_audio(input_mode)
      |> load_next()

    {:ok, socket}
  end

  # Só o FLAC, um de cada vez, e só no modo de áudio. O tipo é o que o gancho declara (`audio/flac`); quem
  # confere o arquivo de verdade é `Audio.from_flac/1`. O `accept` do LiveView não serve aqui, porque o `mime`
  # não conhece a extensão `.flac`.
  defp allow_audio(socket, :audio) do
    allow_upload(socket, :audio,
      accept: :any,
      validator: &flac_entry/1,
      max_entries: 1,
      max_file_size: Audio.max_flac_bytes(),
      auto_upload: true,
      progress: &handle_progress/3
    )
  end

  defp allow_audio(socket, _input_mode), do: socket

  defp flac_entry(%{client_type: "audio/flac"}), do: :ok
  defp flac_entry(_entry), do: {:error, :not_accepted}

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
    assigns = assign(assigns, :recording, recording(assigns))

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
      recording={@recording}
    />
    """
  end

  # O upload, os limites, o id e o progresso do gravador, só no modo de áudio, em que o upload existe.
  defp recording(%{uploads: %{audio: upload}} = assigns) do
    %{
      upload: upload,
      limit_ms: Audio.max_duration_ms(),
      countdown_ms: @countdown_ms,
      key: Session.step_key(assigns.session),
      progress: progress(upload, assigns.checking)
    }
  end

  defp recording(_assigns), do: nil

  # A barra: o upload em curso, com o valor; depois, sem número (`:checking`) até o resultado; sem envio, nada.
  defp progress(_upload, true), do: :checking

  defp progress(upload, false) do
    case for(entry <- upload.entries, upload_errors(upload, entry) == [], do: entry.progress) do
      [percent | _] -> percent
      [] -> nil
    end
  end

  @impl true
  # O fim da fila ou a falta de pacote não têm sessão: um evento atrasado de outra tela não faz nada.
  def handle_event(_event, _params, %{assigns: %{session: nil}} = socket) do
    {:noreply, socket}
  end

  def handle_event("submit", %{"answer" => text}, socket) do
    {:noreply, submit(socket, {:typed, text})}
  end

  # O formulário do upload. O LiveView pede `phx-change` e `phx-submit`, mas o envio começa sozinho
  # (`auto_upload`) e termina em `handle_progress/3`. Aqui só sai o que o LiveView recusou antes de subir.
  def handle_event("check_audio", _params, socket) do
    {:noreply, drop_refused_audio(socket)}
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

  # O resultado do envio da gravação, que rodou fora da tela (veja o módulo).
  @impl true
  def handle_async(:submit, {:ok, result}, socket) do
    {:noreply, socket |> assign(:checking, false) |> apply_submit(result)}
  end

  def handle_async(:submit, {:exit, _reason}, socket) do
    {:noreply,
     socket |> assign(:checking, false) |> send_failed(error_message({:record, :crashed}))}
  end

  # O upload da gravação. Só o arquivo inteiro vira resposta; uma falha no caminho (como a escrita do arquivo
  # provisório) sai sem julgar nada.
  defp handle_progress(:audio, entry, socket) do
    cond do
      upload_errors(socket.assigns.uploads.audio, entry) != [] ->
        {:noreply, socket |> cancel_upload(:audio, entry.ref) |> send_failed(upload_message())}

      entry.done? ->
        flac =
          consume_uploaded_entry(socket, entry, fn %{path: path} -> {:ok, File.read!(path)} end)

        {:noreply, send_audio(socket, flac)}

      true ->
        {:noreply, socket}
    end
  end

  # O fim da fila ou a falta de pacote não têm sessão: uma gravação atrasada de outra tela some sem julgar.
  defp send_audio(%{assigns: %{session: nil}} = socket, _flac), do: socket

  defp send_audio(socket, flac) do
    case Audio.from_flac(flac) do
      {:ok, audio} -> submit_recording(socket, audio)
      {:error, {:invalid_audio, _reason}} -> send_failed(socket, invalid_audio_message())
    end
  end

  # O envio num processo do `FluencyLab.TaskSupervisor`, sem ligação com a tela: se ela cai, ele termina a
  # transação, com o commit ou o rollback, e nada fica pela metade. O `start_async/3` só espera por ele, e o
  # LiveView pode esperar com a tela desenhada (a barra corre sem número).
  defp submit_recording(socket, audio) do
    session = socket.assigns.session

    socket
    |> assign(:checking, true)
    |> start_async(:submit, fn ->
      FluencyLab.TaskSupervisor
      |> Task.Supervisor.async_nolink(fn -> submit_safely(session, audio) end)
      |> Task.await(:infinity)
    end)
  end

  # Uma falha no envio vira erro, registrada sem a mensagem nem os argumentos, que podem ter a voz. Sem isto, o
  # relatório de crash do processo levaria os dois para o log (regra 1).
  defp submit_safely(session, audio) do
    Drills.submit(session, {:audio, audio})
  catch
    kind, reason ->
      Logger.error(
        "drill: the submission of a recording failed\n" <>
          LogPrivacy.format_caught(kind, reason, __STACKTRACE__)
      )

      {:error, {:record, :crashed}}
  end

  # O que o LiveView recusou antes de subir (tipo, tamanho, mais de um arquivo): o envio sai, e o gancho volta
  # ao Send, com a gravação no aparelho.
  defp drop_refused_audio(%{assigns: %{uploads: %{audio: upload}}} = socket) do
    refused = for entry <- upload.entries, upload_errors(upload, entry) != [], do: entry.ref

    if refused == [] and upload_errors(upload) == [] do
      socket
    else
      refused
      |> Enum.reduce(socket, &cancel_upload(&2, :audio, &1))
      |> send_failed(upload_message())
    end
  end

  defp drop_refused_audio(socket), do: socket

  # O envio digitado, que só existe no desenvolvimento e não tem gravação: roda aqui mesmo.
  defp submit(socket, input),
    do: apply_submit(socket, Drills.submit(socket.assigns.session, input))

  # O resultado de um envio, digitado ou gravado. Num erro, nada anda: repetir é só tocar em Send. Quando o
  # drill segue sem gravar, o gancho volta ao Send, porque o mesmo item pode voltar com o mesmo id.
  defp apply_submit(socket, result) do
    case result do
      {:ok, session} ->
        socket |> assign(judge_warning: nil) |> show_step(session)

      {:error, {:pack_changed, _versions}} ->
        message = gettext("The content was updated, so the drill moved on.")
        socket |> recorder_failed() |> show_toast(message) |> load_next()

      {:error, {:stale_session, why}} ->
        socket |> recorder_failed() |> show_toast(stale_message(why)) |> load_next()

      {:error, reason} ->
        send_failed(socket, error_message(reason))
    end
  end

  # O erro de um envio. Com a gravação, o gancho volta ao Send, e o áudio continua no aparelho.
  defp send_failed(socket, message), do: socket |> assign(:error, message) |> recorder_failed()

  defp recorder_failed(%{assigns: %{input_mode: :audio}} = socket),
    do: push_event(socket, "recorder:failed", %{})

  defp recorder_failed(socket), do: socket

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
  defp check_judge(%{assigns: %{input_mode: input_mode}} = socket)
       when input_mode in [:typed, :audio] do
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

  # O S3 sem o bucket: a subida não o cria quando o banco já tem tentativas com áudio (docs/08, "A voz na
  # tentativa"), e repetir não adianta.
  defp error_message({:record, {:storage, {:status, 404}}}) do
    gettext("Recordings can't be saved right now: their storage isn't ready. Nothing was saved.")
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

  # A gravação que chegou, mas não é um FLAC que o drill aceita: o gancho gera sempre um válido.
  defp invalid_audio_message do
    gettext("This recording isn't a valid audio file. Nothing was saved. Record it again.")
  end

  # O upload que o LiveView recusou ou que falhou no caminho.
  defp upload_message do
    gettext("This recording couldn't be sent. Nothing was saved. You can try again.")
  end
end
