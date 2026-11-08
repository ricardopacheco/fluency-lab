defmodule FluencyLabWeb.AudioUpload do
  @moduledoc """
  O upload `:audio` do gancho `Recorder` (`assets/js/recorder.js`), o mesmo nas telas que gravam: o drill e o
  benchmark. O gancho manda o FLAC só no *Send*, uma vez, e o que se faz com ele é de cada tela, no
  `handle_progress/3` dela.

  Só o FLAC, um de cada vez, até `FluencyLab.Audio.max_flac_bytes/0`. O tipo é o que o gancho declara
  (`audio/flac`); quem confere o arquivo de verdade é `Audio.from_flac/1`. O `accept` do LiveView não serve
  aqui, porque o `mime` não conhece a extensão `.flac`.
  """
  use Gettext, backend: FluencyLabWeb.Gettext

  import Phoenix.Component, only: [upload_errors: 1, upload_errors: 2]
  import Phoenix.LiveView, only: [allow_upload: 3, cancel_upload: 3]

  alias FluencyLab.Audio

  # A contagem regressiva nos últimos 10 s da gravação (docs/03, "Gravação"; os 10 s são estimativa do
  # Claude). O limite da gravação e o teto do upload ficam em `FluencyLab.Audio`.
  @countdown_ms 10_000

  @doc "Abre o upload `:audio`, com `progress` como o `handle_progress/3` da tela."
  def allow(socket, progress) do
    allow_upload(socket, :audio,
      accept: :any,
      validator: &flac_entry/1,
      max_entries: 1,
      max_file_size: Audio.max_flac_bytes(),
      auto_upload: true,
      progress: progress
    )
  end

  defp flac_entry(%{client_type: "audio/flac"}), do: :ok
  defp flac_entry(_entry), do: {:error, :not_accepted}

  @doc """
  O que `FluencyLabWeb.DrillComponents.audio_recorder/1` recebe: o upload, os limites, o id do gravador (`key`)
  e o progresso do envio. `checking` é a espera depois do upload, que a barra mostra sem número.
  """
  def recording(upload, key, checking) do
    %{
      upload: upload,
      limit_ms: Audio.max_duration_ms(),
      countdown_ms: @countdown_ms,
      key: key,
      progress: progress(upload, checking)
    }
  end

  # A barra: o upload em curso, com o valor; depois, sem número (`:checking`) até o resultado; sem envio, nada.
  defp progress(_upload, true), do: :checking

  defp progress(upload, false) do
    case for(entry <- upload.entries, upload_errors(upload, entry) == [], do: entry.progress) do
      [percent | _] -> percent
      [] -> nil
    end
  end

  @doc """
  Tira o que o LiveView recusou antes de subir (tipo, tamanho, mais de um arquivo): `{:refused, socket}`, para
  a tela avisar e devolver o gancho ao *Send*, com a gravação no aparelho, ou `{:ok, socket}`, sem mudança.
  """
  def cancel_refused(%{assigns: %{uploads: %{audio: upload}}} = socket) do
    refused = for entry <- upload.entries, upload_errors(upload, entry) != [], do: entry.ref

    if refused == [] and upload_errors(upload) == [] do
      {:ok, socket}
    else
      {:refused, Enum.reduce(refused, socket, &cancel_upload(&2, :audio, &1))}
    end
  end

  def cancel_refused(socket), do: {:ok, socket}

  @doc "A mensagem do upload que o LiveView recusou ou que falhou no caminho."
  def refused_message do
    gettext("This recording couldn't be sent. Nothing was saved. You can try again.")
  end

  @doc "A mensagem da gravação que chegou, mas não é um FLAC que o app aceita: o gancho gera sempre um válido."
  def invalid_message do
    gettext("This recording isn't a valid audio file. Nothing was saved. Record it again.")
  end
end
