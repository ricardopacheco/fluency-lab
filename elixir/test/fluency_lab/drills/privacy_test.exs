defmodule FluencyLab.Drills.PrivacyTest do
  @moduledoc """
  O que o usuário disse fica na sessão enquanto a tela o mostra, e a sessão vai para um *assign* do
  LiveView, cujo estado aparece num relatório de crash. Aqui se derruba um processo de verdade com a sessão
  no estado, no nível de log que imprime esse estado.
  """
  # O nível do Logger é global.
  use FluencyLab.DataCase, async: false

  import ExUnit.CaptureLog
  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import Mox

  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Speech

  @moduletag capture_log: true
  @display "xqzfalanatela"
  @proof "xqzfalanaprova"
  @span "xqzfalanospan"
  @secrets [@display, @proof, @span]

  defmodule Holder do
    @moduledoc "Um processo com a sessão no estado, como um LiveView com a sessão num assign."
    use GenServer

    @impl true
    def init(state), do: {:ok, state}

    @impl true
    def handle_call(:raise, _from, _state), do: raise("boom")

    def handle_call({:bad_call, session}, _from, _state) do
      # Um FunctionClauseError mostra os argumentos: a sessão, de novo.
      {:reply, Session.fired_rule_ids(session, session), nil}
    end
  end

  setup do
    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), pack(), rich_content()))

    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)

    stub(Judge.Mock, :judge, fn _item, answer, version ->
      span = if answer == @display, do: @span, else: "xqzspandaprova"
      {:ok, verdict(:errado, version, hits: [hit("R-A", span)])}
    end)

    :ok
  end

  defp refute_secrets(text) do
    for secret <- @secrets, do: refute(text =~ secret, "vazou #{secret}")
  end

  defp inspected(value), do: inspect(value, limit: :infinity, printable_limit: :infinity)

  defp feedback_session do
    {:ok, session} = Drills.start("T01-001")
    {:ok, session} = Drills.submit(session, {:typed, "#{@display}|#{@proof}"})
    session
  end

  # Derruba um processo com `state` e devolve o relatório, com o estado impresso.
  defp crash_report(state, message) do
    capture_log([level: :debug], fn ->
      {:ok, pid} = GenServer.start(Holder, state)
      ref = Process.monitor(pid)
      catch_exit(GenServer.call(pid, message))
      assert_receive {:DOWN, ^ref, :process, ^pid, _reason}, 1_000
      Logger.flush()
    end)
  end

  test "a sessão guarda a fala para a tela, mas não a mostra num inspect" do
    session = feedback_session()

    assert Session.view(session).you == @display
    assert Session.view(session).marked == [@span]
    refute inspected(session) =~ "xqz"

    assert inspected(session) =~ "T01-001"
    assert inspected(session) =~ "hint"
  end

  test "a prova não fica na memória da sessão" do
    session = feedback_session()

    refute :erlang.term_to_binary(session) |> String.contains?(@proof)
  end

  test "a visão da tela também fica fora do inspect" do
    view = Session.view(feedback_session())

    refute inspected(view) =~ "xqz"
    assert inspected(view) =~ "T01-001"
  end

  test "num crash com a sessão no estado, o relatório mostra a sessão sem a fala" do
    session = feedback_session()
    report = crash_report(session, :raise)

    # A sentinela: o relatório imprime mesmo o estado, ou este teste não provaria nada.
    assert report =~ "State:"
    assert report =~ "#FluencyLab.Drills.Session<"
    assert report =~ "boom"
    refute_secrets(report)
  end

  test "num crash com a sessão e a visão em assigns, como no LiveView" do
    session = feedback_session()
    state = %{socket: %{assigns: %{session: session, view: Session.view(session)}}}
    report = crash_report(state, :raise)

    assert report =~ "State:"
    assert report =~ "#FluencyLab.Drills.Session.View<"
    refute_secrets(report)
  end

  test "num crash em que a sessão é o argumento da função" do
    session = feedback_session()
    report = crash_report(nil, {:bad_call, session})

    assert report =~ "terminating"
    refute_secrets(report)
  end

  test "a carga inteira: conduzir o drill não põe a fala no log, embora as consultas estejam lá" do
    log =
      capture_log([level: :debug], fn ->
        session = feedback_session()
        {:ok, session2} = Drills.submit(session, {:typed, @display})
        {:ok, _} = Drills.advance(session2)
        {:ok, _} = Drills.open_card(session2, "I'm")
        {:ok, _} = Drills.discard(feedback_session())
        Repo.query!("SELECT 'sentinela do log'")
      end)

    assert log =~ "sentinela do log"
    refute_secrets(log)
    refute log =~ "INSERT INTO \"attempts\""
  end

  test "a sessão reaberta na dica: nem no log da leitura, nem no relatório de um crash" do
    feedback_session()

    log =
      capture_log([level: :debug], fn ->
        assert {:ok, %Session{state: :hint} = resumed} = Drills.start("T01-001")
        assert Session.view(resumed).you == @display
        refute inspected(resumed) =~ "xqz"
        Repo.query!("SELECT 'sentinela do log'")
      end)

    assert log =~ "sentinela do log"
    refute_secrets(log)

    {:ok, resumed} = Drills.start("T01-001")
    refute :erlang.term_to_binary(resumed) |> String.contains?(@proof)

    report = crash_report(resumed, :raise)
    assert report =~ "#FluencyLab.Drills.Session<"
    refute_secrets(report)
  end

  test "os erros do contexto não trazem a fala" do
    session = feedback_session()

    stub(Judge.Mock, :judge, fn _item, _answer, _version -> {:error, :invalid_request} end)

    log =
      capture_log(fn ->
        assert {:error, {:judge, :invalid_request}} = Drills.submit(session, {:typed, @display})
      end)

    assert log =~ "invalid"
    refute_secrets(log)

    previous = Application.fetch_env!(:fluency_lab, Speech)
    on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
    Application.put_env(:fluency_lab, Speech, impl: Speech.NotConfigured)

    result = Drills.submit(session, {:typed, @display})
    assert {:error, {:speech, :not_configured}} = result
    refute_secrets(inspected(result))

    stub(Judge.Mock, :judge, fn _item, _answer, _version ->
      {:ok, verdict(:errado, "2020.01.01-1", hits: [hit("R-A", @span)])}
    end)

    Application.put_env(:fluency_lab, Speech, previous)
    result = Drills.submit(session, {:typed, @display})
    assert {:error, {:pack_changed, _}} = result
    refute_secrets(inspected(result))

    stub(Judge.Mock, :judge, fn _item, _answer, pack ->
      {:ok, verdict(:errado, pack, hits: [hit("R-A", @span)])}
    end)

    # Uma sessão que não conhece a tentativa já gravada no item, como a de outra aba.
    result = Drills.submit(%{session | seen_attempt_id: nil}, {:typed, @display})
    assert {:error, {:stale_session, :item_changed}} = result
    refute_secrets(inspected(result))
  end

  test "a transcrição devolvida não mostra a fala num inspect" do
    assert {:ok, transcription} = Speech.transcribe({:typed, "#{@display}|#{@proof}"})

    refute_secrets(inspected(transcription))
    refute_secrets(inspected({:ok, transcription}))
  end
end
