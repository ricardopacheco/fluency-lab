defmodule FluencyLabWeb.BenchmarkLive do
  @moduledoc """
  A tela do roteiro do benchmark de transcrição (docs/07, itens 8 e 62): uma frase por vez, das 119 de
  `FluencyLab.Benchmark`, gravada pelo mesmo gancho `Recorder` e pelo mesmo upload do drill
  (`FluencyLabWeb.AudioUpload`), para passar pelo caminho do uso real. Não é treino: não há transcrição nem
  tentativa, e nada conta.

    * **A frase fica na URL** (`?id=GS-005`): reload e reconexão voltam a ela, e o id do gravador, que sai do ID
      da frase, não muda, então a gravação ainda não enviada fica no aparelho. Sem id, ou com um desconhecido,
      a tela abre na primeira não gravada.
    * **O envio** roda aqui mesmo, sem processo à parte: é um `put` só, sem transação, e o objeto é o próprio
      registro. Guardada a gravação, a tela vai para a próxima não gravada depois desta, ou para o fim, com
      todas gravadas. Num erro, nada anda, e o `recorder:failed` devolve o gancho ao *Send*.
    * **Trocar de frase no meio de um envio** cancela o upload: a gravação de uma frase nunca vai para a chave
      de outra.
    * **Sem o S3** (`FluencyLab.Storage.NotConfigured`, sem a voz) ou com ele fora do ar ao abrir, um aviso
      fica no lugar do gravador.

  O FLAC só passa por `handle_progress/3` e por `FluencyLab.Benchmark.save/2`, e os erros do `Storage` não o
  carregam (regra 1).
  """
  use FluencyLabWeb, :live_view

  import FluencyLabWeb.DrillComponents, only: [audio_recorder: 1, notices: 1, progress: 1]

  alias FluencyLab.Audio
  alias FluencyLab.Benchmark
  alias FluencyLabWeb.AudioUpload

  @impl true
  def mount(_params, _session, socket) do
    socket = assign(socket, page_title: gettext("Transcription benchmark"), error: nil)

    case Benchmark.recorded() do
      {:ok, recorded} ->
        {:ok,
         socket
         |> assign(recorded: recorded, unavailable: nil)
         |> AudioUpload.allow(&handle_progress/3)}

      {:error, reason} ->
        {:ok, assign(socket, recorded: MapSet.new(), unavailable: unavailable_message(reason))}
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    sentence =
      Enum.find(Benchmark.sentences(), &(&1.id == params["id"])) ||
        next_unrecorded(nil, socket.assigns.recorded)

    {previous, next} = neighbors(sentence)

    {:noreply,
     socket
     |> cancel_sending()
     |> assign(sentence: sentence, previous: previous, next: next, error: nil)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex min-h-dvh justify-center bg-base-100 p-space-4 text-base-content md:p-space-5 lg:p-space-6">
      <main class="flex w-full max-w-reading flex-col gap-space-4 lg:gap-space-5">
        <.progress done={MapSet.size(@recorded)} total={length(Benchmark.sentences())} />
        <section :if={@sentence} id="sentence" class={card_class()}>
          <span class="text-caption uppercase tracking-[.04em] text-base-muted">{@sentence.id}</span>
          <p id="sentence-text" class="text-prompt">{@sentence.text}</p>
          <p class="text-body-sm text-base-muted">
            {gettext("Read it exactly as written, including the mistakes.")}
          </p>
          <span
            :if={@sentence.id in @recorded}
            id="recorded"
            class="inline-flex w-fit items-center gap-space-1 rounded-field bg-result-correct px-space-2 py-0.5 text-label text-success-content"
          >
            <.icon name="hero-check" class="size-4" />{gettext("Recorded")}
          </span>
        </section>
        <nav :if={@sentence} class="flex gap-space-2">
          <.link :if={@previous} id="previous" patch={path(@previous)} class={nav_class()}>
            {gettext("Previous")}
          </.link>
          <.link :if={@next} id="next" patch={path(@next)} class={nav_class()}>
            {gettext("Next")}
          </.link>
        </nav>
        <section :if={!@sentence} id="all-recorded" class={card_class()}>
          <h1 class="text-title">{gettext("All sentences are recorded.")}</h1>
          <.link patch={path(hd(Benchmark.sentences()))} class={nav_class()}>
            {gettext("Back to the first sentence")}
          </.link>
        </section>
        <div class="flex-1" />
        <.notices error={@unavailable || @error} />
        <.audio_recorder
          :if={@sentence && !@unavailable && connected?(@socket)}
          recording={AudioUpload.recording(@uploads.audio, @sentence.id, false)}
          progress_label={gettext("Saving the recording…")}
        />
      </main>
    </div>

    <Layouts.flash_group flash={@flash} />
    """
  end

  @impl true
  def handle_event("check_audio", _params, socket) do
    case AudioUpload.cancel_refused(socket) do
      {:ok, socket} -> {:noreply, socket}
      {:refused, socket} -> {:noreply, failed(socket, AudioUpload.refused_message())}
    end
  end

  # O Try again: a gravação descartada nunca sai do aparelho, e aqui não há o que contar.
  def handle_event("discard", _params, socket), do: {:noreply, socket}

  defp handle_progress(:audio, entry, socket) do
    cond do
      upload_errors(socket.assigns.uploads.audio, entry) != [] ->
        {:noreply,
         socket |> cancel_upload(:audio, entry.ref) |> failed(AudioUpload.refused_message())}

      entry.done? ->
        flac =
          consume_uploaded_entry(socket, entry, fn %{path: path} -> {:ok, File.read!(path)} end)

        {:noreply, save(socket, flac)}

      true ->
        {:noreply, socket}
    end
  end

  defp save(socket, flac) do
    sentence = socket.assigns.sentence

    with {:ok, audio} <- Audio.from_flac(flac),
         :ok <- Benchmark.save(sentence, audio) do
      recorded = MapSet.put(socket.assigns.recorded, sentence.id)

      socket
      |> assign(:recorded, recorded)
      |> push_patch(to: path(next_unrecorded(sentence.id, recorded)))
    else
      {:error, {:invalid_audio, _reason}} -> failed(socket, AudioUpload.invalid_message())
      {:error, reason} -> failed(socket, save_message(reason))
    end
  end

  # Num erro, nada anda, e o gancho volta ao Send, com a gravação no aparelho.
  defp failed(socket, message),
    do: socket |> assign(:error, message) |> push_event("recorder:failed", %{})

  defp cancel_sending(%{assigns: %{uploads: %{audio: upload}}} = socket) do
    for(entry <- upload.entries, not entry.done?, do: entry.ref)
    |> Enum.reduce(socket, &cancel_upload(&2, :audio, &1))
  end

  defp cancel_sending(socket), do: socket

  # A primeira não gravada depois de `current`, dando a volta; sem `current`, a primeira de todas.
  defp next_unrecorded(current, recorded) do
    {before, from} = Enum.split_while(Benchmark.sentences(), &(&1.id != current))
    Enum.find(Enum.drop(from, 1) ++ before, &(&1.id not in recorded))
  end

  defp neighbors(nil), do: {nil, nil}

  defp neighbors(sentence) do
    sentences = Benchmark.sentences()
    index = Enum.find_index(sentences, &(&1.id == sentence.id))
    {if(index > 0, do: Enum.at(sentences, index - 1)), Enum.at(sentences, index + 1)}
  end

  defp path(nil), do: ~p"/benchmark"
  defp path(sentence), do: ~p"/benchmark?id=#{sentence.id}"

  defp card_class,
    do: "flex flex-col items-start gap-space-2 rounded-box bg-base-200 p-space-4 md:p-space-5"

  defp nav_class, do: "btn btn-outline min-h-touch flex-1"

  # O S3 sem o bucket: repetir não adianta (docs/08, "A voz na tentativa").
  defp save_message({:status, 404}) do
    gettext("Recordings can't be saved right now: their storage isn't ready. Nothing was saved.")
  end

  defp save_message(_reason), do: gettext("This couldn't be saved. You can try again.")

  defp unavailable_message(:not_configured) do
    gettext("Recordings can't be saved in this installation: their storage isn't set up.")
  end

  defp unavailable_message(_reason) do
    gettext(
      "Recordings can't be saved right now: their storage isn't available. Reload the page to try again."
    )
  end
end
