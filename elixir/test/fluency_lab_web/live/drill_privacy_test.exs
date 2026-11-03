defmodule FluencyLabWeb.DrillPrivacyTest do
  @moduledoc """
  O que o usuário disse (regra 1), na tela de verdade. `test/fluency_lab/drills/privacy_test.exs` derruba um
  `GenServer` que só imita o LiveView; aqui, cai o LiveView, com o evento real como última mensagem, no
  `mount` ou depois dele, no nível de log que imprime tudo.
  """
  # O nível do Logger é global.
  use FluencyLabWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import FluencyLabWeb.DrillLiveHelpers
  import Mox
  import Phoenix.LiveViewTest

  alias FluencyLab.Content
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Status

  @moduletag capture_log: true

  @typed "xqzfalanoformulario"
  @first "xqzfaladadica"

  setup do
    content = %{rich_content() | items: [rich_item(:transform)]}

    assert {:ok, %{status: :loaded}} =
             Content.load_pack(write_pack(packs_root(), pack(), content))

    status = %Status{
      status: :ok,
      pack_version: pack(),
      content_sha256: loaded_pack().content_sha256,
      judge_code_sha256: "c",
      problems: []
    }

    stub(Judge.Mock, :health, fn -> {:ok, status} end)

    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)

    :ok
  end

  defp stub_wrong do
    stub(Judge.Mock, :judge, fn _item, answer, version ->
      {:ok, verdict(:errado, version, hits: [hit("R-A", answer)])}
    end)
  end

  # Deixa a dica na tela, com a primeira fala na sessão, e derruba o LiveView no envio seguinte.
  defp crash_on_submit(conn, crash) do
    stub_wrong()
    view = open(conn)
    say(view, @first)
    assert render(view) =~ @first

    Process.unlink(view.pid)
    Process.flag(:trap_exit, true)
    ref = Process.monitor(view.pid)
    stub(Judge.Mock, :judge, crash)

    capture_log([level: :debug], fn ->
      catch_exit(say(view, @typed))
      assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 1_000
      Logger.flush()
    end)
  end

  describe "o relatório de crash de um LiveView de verdade" do
    test "num raise: a última mensagem, o estado e a mensagem do erro ficam fora", %{conn: conn} do
      report =
        crash_on_submit(conn, fn _item, answer, _version ->
          raise "boom with #{answer}"
        end)

      # A sentinela: o relatório é mesmo o do LiveView, com a última mensagem e o estado.
      assert report =~ "terminating"
      assert report =~ "Last message"
      assert report =~ "submit"
      assert report =~ "State:"
      assert report =~ "FluencyLabWeb.DrillLive"
      assert report =~ "RuntimeError"

      refute report =~ @typed
      refute report =~ @first
      refute report =~ "xqz"
    end

    test "quando a pilha traria o texto como argumento", %{conn: conn} do
      report = crash_on_submit(conn, fn _item, answer, _version -> String.to_integer(answer) end)

      assert report =~ "badarg"
      # O lugar do erro continua lá.
      assert report =~ "binary_to_integer/1"
      refute report =~ "xqz"
    end

    test "numa FunctionClauseError com a fala nos argumentos", %{conn: conn} do
      report =
        crash_on_submit(conn, fn _item, answer, _version ->
          (fn :never -> :ok end).(answer)
        end)

      assert report =~ "FunctionClauseError"
      refute report =~ "xqz"
    end

    test "num evento cujo campo o filtro não conhece, a última mensagem fica fora", %{conn: conn} do
      stub_wrong()
      view = open(conn)

      Process.unlink(view.pid)
      Process.flag(:trap_exit, true)
      ref = Process.monitor(view.pid)

      report =
        capture_log([level: :debug], fn ->
          catch_exit(render_click(view, "feedback_page", %{"to" => "xqznofiltro"}))
          assert_receive {:DOWN, ^ref, :process, _pid, _reason}, 1_000
          Logger.flush()
        end)

      assert report =~ "terminating"
      assert report =~ ~s(name: "feedback_page")
      refute Regex.replace(~r/HANDLE EVENT.*\n.*Parameters.*\n/, report, "") =~ "xqz"
    end

    test "numa queda no mount da dica reaberta: a fala não vai para o HTML puro nem para o log",
         %{
           conn: conn
         } do
      stub_wrong()
      view = open(conn)
      say(view, @first)
      stop(view)

      # A primeira resposta, em HTML puro, reabre a dica sem a fala.
      static = conn |> get(~p"/drill") |> html_response(200)
      assert static =~ "reminder R-A"
      refute static =~ "xqz"

      # No mount conectado, a dica reaberta cai, com uma mensagem que traz a fala.
      stub(Judge.Mock, :health, fn -> raise "boom with #{@first}" end)
      Process.flag(:trap_exit, true)

      report =
        capture_log([level: :debug], fn ->
          catch_exit(live(conn, ~p"/drill"))
          Logger.flush()
        end)

      # A sentinela: o relatório é mesmo o do join do LiveView, com a última mensagem e o motivo.
      assert report =~ "terminating"
      assert report =~ "Last message"
      assert report =~ "join:"
      assert report =~ "lv:"
      assert report =~ "RuntimeError"
      assert report =~ "with the details hidden"

      refute report =~ @first
      refute report =~ "xqz"
    end

    test "o tradutor só mexe no relatório de um LiveView" do
      report = %{
        label: {:gen_server, :terminate},
        name: self(),
        last_message: "xqz",
        state: %{not_a: :socket},
        reason: {%RuntimeError{message: "xqz"}, []},
        client_info: :undefined
      }

      assert FluencyLabWeb.LogPrivacy.translate(:debug, :error, :report, {:logger, report}) ==
               :none
    end
  end

  describe "os logs de parâmetros, em nível debug" do
    test "o evento do formulário aparece, com o campo filtrado", %{conn: conn} do
      stub_wrong()

      log =
        capture_log([level: :debug], fn ->
          view = open(conn)
          say(view, @typed)
          Logger.flush()
        end)

      assert log =~ "HANDLE EVENT"
      assert log =~ "submit"
      assert log =~ "[FILTERED]"
      refute log =~ @typed
    end

    test "o filtro cobre o campo da resposta, e os outros eventos não trazem texto", %{conn: conn} do
      stub_wrong()

      assert Phoenix.Logger.filter_values(%{"answer" => "xqz"}) == %{"answer" => "[FILTERED]"}

      log =
        capture_log([level: :debug], fn ->
          view = open(conn)
          say(view, @typed)
          view |> element("#pt-button") |> render_click()
          view |> element("#discard-button") |> render_click()
          render_click(view, "open_card", %{"contraction" => "I'm"})
          Logger.flush()
        end)

      refute log =~ "xqz"
    end

    test "a tentativa não vai para o log de consultas, com a tela inteira no caminho", %{
      conn: conn
    } do
      stub_wrong()

      log =
        capture_log([level: :debug], fn ->
          view = open(conn)
          say(view, @first)
          say(view, @typed)
          stop(view)
          open(conn)
          FluencyLab.Repo.query!("SELECT 'sentinela do log'")
          Logger.flush()
        end)

      assert log =~ "sentinela do log"
      refute log =~ "xqz"
    end

    defp stop(view) do
      ref = Process.monitor(view.pid)
      Process.unlink(view.pid)
      GenServer.stop(view.pid, :normal)
      assert_receive {:DOWN, ^ref, _, _, _}, 1_000
    end
  end

  describe "o que fica em memória" do
    test "o texto digitado não vira assign", %{conn: conn} do
      stub_wrong()
      view = open(conn)
      say(view, @typed)

      %{socket: socket} = :sys.get_state(view.pid)

      # O que a tela está mostrando fica na sessão e na visão, que se escondem num inspect. Fora delas, nada.
      rest = Map.drop(socket.assigns, [:session, :view])
      refute inspect(rest, limit: :infinity, printable_limit: :infinity) =~ @typed
      refute inspect(socket.assigns.session, limit: :infinity) =~ @typed
      refute inspect(socket.assigns.view, limit: :infinity) =~ @typed
    end

    test "o texto não entra na URL do LiveView", %{conn: conn} do
      stub_wrong()
      view = open(conn)
      say(view, @typed)

      refute render(view) =~ "?answer"
      refute_redirected(view)
    end
  end
end
