defmodule FluencyLabWeb.BenchmarkLiveTest do
  @moduledoc """
  A tela do roteiro do benchmark, sem navegador, com o `Storage` no Mox. O áudio vem das fixtures do contrato,
  todas sintéticas. O gancho `Recorder` é o do drill, e o que só o navegador faz fica para o teste manual no
  Chrome (`elixir/README.md`, "A tela do benchmark").
  """
  use FluencyLabWeb.ConnCase, async: false

  import FluencyLabWeb.DrillLiveHelpers, only: [text_of: 2]
  import Mox
  import Phoenix.LiveViewTest

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Benchmark
  alias FluencyLab.Repo
  alias FluencyLab.SpeechContract
  alias FluencyLab.Storage

  setup :verify_on_exit!

  @flac SpeechContract.fixture("silence-1500ms.flac")

  defp key(id), do: Enum.find(Benchmark.sentences(), &(&1.id == id)).key

  # O S3 com as gravações destas frases, no texto atual.
  defp recorded(ids) do
    keys = Enum.map(ids, &key/1)
    stub(Storage.Mock, :list, fn "benchmark/", nil -> {:ok, %{keys: keys, next: nil}} end)
  end

  defp all_ids, do: Enum.map(Benchmark.sentences(), & &1.id)

  defp open(conn, path \\ ~p"/benchmark") do
    {:ok, view, _html} = live(conn, path)
    view
  end

  defp upload(view, name, content, type \\ "audio/flac") do
    view
    |> file_input("#audio-upload", :audio, [%{name: name, content: content, type: type}])
    |> render_upload(name)
  end

  defp shown(view), do: text_of(render(view), "#sentence-text")
  defp attempts, do: Repo.aggregate(Attempt, :count)

  describe "a frase" do
    test "na primeira resposta, em HTML puro, aparece sem o gravador", %{conn: conn} do
      recorded([])
      html = conn |> get(~p"/benchmark") |> html_response(200)

      assert html =~ "He work from home on Fridays."
      assert html =~ "Read it exactly as written, including the mistakes."
      refute html =~ "phx-hook=\"Recorder\""
    end

    test "sem id, a primeira não gravada; o progresso conta as gravadas", %{conn: conn} do
      recorded(["GS-001", "GS-002"])
      view = open(conn)

      assert shown(view) == "She don't like long meetings."
      assert text_of(render(view), "header") == "2 / 119"
      refute has_element?(view, "#recorded")
    end

    test "com ?id=, abre nela, com a marca da gravada; um id desconhecido cai na primeira não gravada",
         %{conn: conn} do
      recorded(["GS-001"])

      view = open(conn, ~p"/benchmark?id=GS-001")
      assert shown(view) == "He work from home on Fridays."
      assert text_of(render(view), "#recorded") == "Recorded"

      assert shown(open(conn, ~p"/benchmark?id=GS-000")) == "He works from home on Fridays."
    end

    test "anterior e próxima seguem a ordem do roteiro, sem nada antes da primeira e depois da última",
         %{conn: conn} do
      recorded([])
      view = open(conn, ~p"/benchmark?id=GS-001")

      refute has_element?(view, "#previous")
      view |> element("#next") |> render_click()
      assert_patch(view, ~p"/benchmark?id=GS-002")
      assert shown(view) == "He works from home on Fridays."

      view |> element("#previous") |> render_click()
      assert_patch(view, ~p"/benchmark?id=GS-001")

      last = List.last(Benchmark.sentences())
      view = open(conn, ~p"/benchmark?id=#{last.id}")
      assert has_element?(view, "#previous")
      refute has_element?(view, "#next")
    end
  end

  describe "o gravador" do
    test "é o do drill, com o id da frase e os mesmos limites", %{conn: conn} do
      recorded([])
      view = open(conn)

      assert has_element?(view, "#recorder-GS-001[phx-hook=Recorder][phx-update=ignore]")

      assert has_element?(
               view,
               "#recorder-GS-001[data-limit-ms='60000'][data-countdown-ms='10000']"
             )

      assert has_element?(view, "form#audio-upload[phx-change=check_audio] input[name=audio]")
    end

    test "a barra do envio tem o nome desta tela", %{conn: conn} do
      recorded([])
      view = open(conn)

      view
      |> file_input("#audio-upload", :audio, [
        %{name: "a.flac", content: @flac, type: "audio/flac"}
      ])
      |> render_upload("a.flac", 50)

      assert has_element?(view, "#send-progress[value='50'][aria-label='Saving the recording…']")
    end

    test "o Try again não chega ao S3 nem muda a tela", %{conn: conn} do
      recorded([])
      view = open(conn)
      before = render(view)

      render_hook(view, "discard", %{})

      assert render(view) == before
    end
  end

  describe "o envio" do
    test "guarda o FLAC na chave da frase, sem tentativa, e vai para a próxima não gravada", %{
      conn: conn
    } do
      recorded(["GS-002"])
      first = key("GS-001")
      expect(Storage.Mock, :put, fn ^first, @flac -> :ok end)
      view = open(conn)

      upload(view, "answer.flac", @flac)

      assert_patch(view, ~p"/benchmark?id=GS-003")
      assert text_of(render(view), "header") == "2 / 119"
      refute has_element?(view, "#drill-error")
      assert attempts() == 0
    end

    test "regravar sobrescreve a mesma chave, e a próxima não gravada pode vir antes", %{
      conn: conn
    } do
      recorded(all_ids() -- ["GS-001"])
      %{key: last_key} = last = List.last(Benchmark.sentences())
      expect(Storage.Mock, :put, fn ^last_key, @flac -> :ok end)

      view = open(conn, ~p"/benchmark?id=#{last.id}")
      assert has_element?(view, "#recorded")
      upload(view, "answer.flac", @flac)

      assert_patch(view, ~p"/benchmark?id=GS-001")
      assert text_of(render(view), "header") == "118 / 119"
    end

    test "a última que faltava leva ao fim, com todas gravadas", %{conn: conn} do
      recorded(all_ids() -- ["GS-005"])
      expect(Storage.Mock, :put, fn _key, @flac -> :ok end)
      view = open(conn)
      assert shown(view) == "Where you work?"

      upload(view, "answer.flac", @flac)

      assert_patch(view, ~p"/benchmark")
      assert text_of(render(view), "#all-recorded") =~ "All sentences are recorded."
      assert text_of(render(view), "header") == "119 / 119"
      refute has_element?(view, "[phx-hook=Recorder]")

      view |> element("#all-recorded a") |> render_click()
      assert_patch(view, ~p"/benchmark?id=GS-001")
      assert has_element?(view, "#recorder-GS-001")
    end

    test "um FLAC que não passa na conferência não chega ao S3", %{conn: conn} do
      recorded([])
      deny(Storage.Mock, :put, 2)
      view = open(conn)

      upload(view, "answer.flac", SpeechContract.fixture("silence-1500ms-no-length.flac"))

      assert text_of(render(view), "#drill-error") =~ "This recording isn't a valid audio file"
      assert_push_event(view, "recorder:failed", %{})
      assert shown(view) == "He work from home on Fridays."
    end

    test "o que não é audio/flac é recusado antes de subir", %{conn: conn} do
      recorded([])
      deny(Storage.Mock, :put, 2)
      view = open(conn)

      assert {:error, [[_ref, :not_accepted]]} = upload(view, "answer.wav", "RIFF", "audio/wav")
      render_change(view, "check_audio", %{})

      assert text_of(render(view), "#drill-error") =~ "This recording couldn't be sent"
      assert_push_event(view, "recorder:failed", %{})
    end

    test "um erro do S3: a mensagem, sem andar, e o envio seguinte funciona", %{conn: conn} do
      recorded([])
      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:unavailable, :timeout}} end)
      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:status, 404}} end)
      expect(Storage.Mock, :put, fn _key, _flac -> :ok end)
      view = open(conn)

      upload(view, "answer.flac", @flac)
      assert text_of(render(view), "#drill-error") == "This couldn't be saved. You can try again."
      assert_push_event(view, "recorder:failed", %{})
      assert has_element?(view, "#recorder-GS-001")

      upload(view, "answer.flac", @flac)

      assert text_of(render(view), "#drill-error") ==
               "Recordings can't be saved right now: their storage isn't ready. Nothing was saved."

      upload(view, "answer.flac", @flac)
      assert_patch(view, ~p"/benchmark?id=GS-002")
      refute has_element?(view, "#drill-error")
    end

    test "trocar de frase no meio do envio cancela o upload", %{conn: conn} do
      recorded([])
      deny(Storage.Mock, :put, 2)
      view = open(conn)

      input =
        file_input(view, "#audio-upload", :audio, [
          %{name: "a.flac", content: @flac, type: "audio/flac"}
        ])

      render_upload(input, "a.flac", 50)
      view |> element("#next") |> render_click()

      assert shown(view) == "He works from home on Fridays."
      refute has_element?(view, "#send-progress")

      # O resto do arquivo não tem mais para onde ir.
      catch_exit(render_upload(input, "a.flac", 50))
    end
  end

  describe "sem o S3" do
    test "sem a voz, o aviso fica no lugar do gravador", %{conn: conn} do
      stub(Storage.Mock, :list, fn _prefix, _continuation -> {:error, :not_configured} end)
      view = open(conn)

      assert text_of(render(view), "#drill-error") ==
               "Recordings can't be saved in this installation: their storage isn't set up."

      assert shown(view) == "He work from home on Fridays."
      refute has_element?(view, "[phx-hook=Recorder]")
      refute has_element?(view, "#audio-upload")
    end

    test "fora do ar ao abrir, o aviso pede para recarregar", %{conn: conn} do
      stub(Storage.Mock, :list, fn _prefix, _continuation ->
        {:error, {:unavailable, :econnrefused}}
      end)

      assert text_of(render(open(conn)), "#drill-error") =~ "Reload the page to try again."
    end
  end

  describe "a gravação fora dos logs (regra 1)" do
    @describetag capture_log: true

    setup do
      level = Logger.level()
      Logger.configure(level: :debug)
      on_exit(fn -> Logger.configure(level: level) end)
    end

    test "uma exceção no envio não leva o FLAC ao log", %{conn: conn} do
      recorded([])
      flac = SpeechContract.fixture("sine-440hz-500ms.flac")
      tail = flac |> binary_part(byte_size(flac) - 24, 24) |> Base.encode16()

      stub(Storage.Mock, :put, fn _key, body ->
        raise "boom with #{Base.encode16(body)} #{inspect(body, limit: :infinity)}"
      end)

      view = open(conn)
      Process.unlink(view.pid)
      Process.flag(:trap_exit, true)
      ref = Process.monitor(view.pid)

      log =
        ExUnit.CaptureLog.capture_log([level: :debug], fn ->
          catch_exit(upload(view, "answer.flac", flac))
          assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 1_000
          Logger.flush()
        end)

      assert log =~ "RuntimeError"
      refute log =~ tail
      refute log =~ "102, 76, 97, 67"
      refute log =~ "fLaC"
    end
  end
end
