defmodule FluencyLab.Drills.ResumeTest do
  @moduledoc """
  A sessão que se perde depois de um primeiro erro volta à dica no mesmo dia (decisão do usuário,
  2026-11-02). "Perder" aqui é só chamar `Drills.start/2` de novo: a sessão em memória não passa adiante.
  O texto digitado escolhe o veredito, como em `FluencyLab.DrillsTest`.
  """
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import Mox

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.{Attempt, SupportEvent}
  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge

  @pack "2026.01.01-1"
  @cue "T01-001"
  @transform "T01-002"
  @frame "T01-003"
  @chunk "T01-004"
  # Meio-dia em São Paulo.
  @noon ~U[2026-11-02 15:00:00Z]
  @day ~D[2026-11-02]
  @tomorrow ~U[2026-11-03 15:00:00Z]
  @next_day ~D[2026-11-03]

  setup :verify_on_exit!

  setup do
    previous = Application.fetch_env!(:fluency_lab, Attempts.Clock)
    Application.put_env(:fluency_lab, Attempts.Clock, timezone: "America/Sao_Paulo")
    on_exit(fn -> Application.put_env(:fluency_lab, Attempts.Clock, previous) end)

    root = packs_root()
    assert {:ok, %{status: :loaded}} = Content.load_pack(write_pack(root, @pack, rich_content()))

    stub(Judge.Mock, :judge, fn _item, answer, version -> {:ok, scripted(answer, version)} end)

    %{root: root}
  end

  defp scripted("right" <> _, version), do: verdict(:certo, version)
  defp scripted("wrong" <> _, version), do: verdict(:errado, version)

  defp scripted("rule" <> _ = said, version) do
    verdict(:errado, version, hits: [hit("R-B", said)])
  end

  defp scripted("yes, i'm" = said, version) do
    verdict(:errado, version, hits: [hit("P-CONTRACTIONS", said)])
  end

  defp scripted(_unknown, version) do
    verdict(:nao_reconhecido, version, review: [:nao_reconhecido])
  end

  defp start!(item_id \\ @cue, opts \\ []) do
    assert {:ok, %Session{} = session} = Drills.start(item_id, Keyword.put_new(opts, :now, @noon))
    session
  end

  defp submit!(session, text, opts \\ []) do
    assert {:ok, %Session{} = next} =
             Drills.submit(session, {:typed, text}, Keyword.put_new(opts, :now, @noon))

    next
  end

  # Um caminho: cada passo é um texto ou {texto, opções}.
  defp walk(steps, item_id \\ @cue) do
    Enum.reduce(steps, start!(item_id), fn
      :advance, session ->
        {:ok, next} = Drills.advance(session)
        next

      {text, opts}, session ->
        submit!(session, text, opts)

      text, session ->
        submit!(session, text)
    end)
  end

  defp attempt_count, do: Repo.aggregate(Attempt, :count)
  defp event_count, do: Repo.aggregate(SupportEvent, :count)
  defp pending?(item_id), do: MapSet.member?(Attempts.pending_hint_item_ids(@day), item_id)

  describe "retoma: a última tentativa é a primeira errada" do
    for {name, steps} <- [
          {"a primeira resposta", ["wrong"]},
          {"depois de Say it again", ["right|wrong", "wrong"]},
          {"depois de dois Say it again", ["right|wrong", "wrong|unknown", "wrong"]},
          {"depois de não reconhecida", ["unknown", "wrong"]},
          {"depois de autocorreção", [{"right", self_corrected: true}, "wrong"]},
          {"com regra fixa", ["rule she work"]},
          {"com regra fixa, depois de Say it again", ["right|wrong", "rule she work"]}
        ] do
      test "#{name}: a sessão reaberta é igual à que se perdeu" do
        lost = walk(unquote(Macro.escape(steps)))
        assert lost.state == :hint

        resumed = start!()

        assert resumed == lost
        assert Session.view(resumed) == Session.view(lost)
        assert pending?(@cue)
      end
    end

    test "next_session reabre na dica" do
      lost = walk(["rule she work"])

      assert {:ok, ^lost} = Drills.next_session(now: @noon)
    end

    test "a tela é a original: a fala, o trecho, as regras que dispararam e nada do passo 3" do
      walk(["rule she work"])
      view = Session.view(start!())

      assert view.state == :hint
      assert view.you == "rule she work"
      assert view.marked == ["rule she work"]
      assert view.hint == %{kind: :reminders, reminders: ["reminder R-B"], rule_ids: ["R-B"]}
      assert view.answer == nil
      assert view.examples == []
      assert view.rules == []
    end

    test "fora da lista, sem regra fixa: as regras do item" do
      walk(["wrong"], @transform)

      view = Session.view(start!(@transform))
      assert view.hint.rule_ids == ["R-A", "R-B"]
      assert view.marked == []
    end

    test "a regra que só disparou na prova volta, sem trecho marcado" do
      walk(["wrong here|rule proof"])

      view = Session.view(start!())
      assert view.you == "wrong here"
      assert view.hint.rule_ids == ["R-B"]
      assert view.marked == []
    end

    test "a ficha da regra ligada à P-CONTRACTIONS continua abrindo" do
      walk(["yes, i'm"])

      view = Session.view(start!())
      assert view.opens_cards == ["I'm"]
      assert view.you_contractions == ["I'm"]
    end

    test "a transcrição de prova fica fora da sessão, e a de exibição, fora do inspect" do
      walk(["wrong xqzdisplay|wrong xqzproof"])

      resumed = start!()
      refute :erlang.term_to_binary(resumed) |> String.contains?("xqzproof")
      assert Session.view(resumed).you == "wrong xqzdisplay"
      refute inspect(resumed, limit: :infinity) =~ "xqz"
    end

    test "um descarte depois da errada não é tentativa: continua retomando" do
      lost = walk(["wrong"])
      assert {:ok, ^lost} = Drills.discard(lost, now: @noon)

      assert start!() == lost
    end
  end

  describe "a retomada não grava nada" do
    test "nem tentativa, nem outro hint_shown, mesmo reabrindo várias vezes" do
      walk(["wrong"])
      attempts = attempt_count()
      events = event_count()

      start!()
      start!()
      assert {:ok, %Session{state: :hint}} = Drills.next_session(now: @noon)

      assert attempt_count() == attempts
      assert event_count() == events
      assert Attempts.support_summary(@cue, @day).hint_shown == 1
    end

    test "o botão PT e a ficha citam a tentativa original" do
      lost = walk(["rule she work"])
      resumed = start!()

      assert resumed.attempt_id == lost.attempt_id
      assert {:ok, ["rule_pt R-B"]} = Drills.open_pt(resumed, now: @noon)
      assert {:ok, _card} = Drills.open_card(resumed, "I'm", now: @noon)

      kinds =
        Repo.all(from e in SupportEvent, where: e.attempt_id == ^lost.attempt_id, select: e.kind)

      assert Enum.sort(kinds) == [:card_opened, :hint_shown, :pt_opened]
      assert event_count() == 3
    end
  end

  describe "a tentativa seguinte vale normalmente" do
    test "errada e certa dá 50, com a contagem até acertar" do
      walk(["wrong"])
      next = start!() |> submit!("right")

      assert next.state == :correct
      assert Attempts.day_score(@cue, @day) == 50
      assert [%Attempt{tries_to_correct: nil}, %Attempt{tries_to_correct: 2}] = Repo.all(Attempt)
      refute pending?(@cue)
      refute @cue in Drills.queue(now: @noon).items
    end

    test "errada e errada dá 0, com o passo 3 e o treino, que não conta" do
      walk(["wrong"])
      answer = start!() |> submit!("wrong")

      assert answer.state == :answer
      assert Session.view(answer).answer.text == "I need to sleep."
      assert Attempts.day_score(@cue, @day) == 0
      refute pending?(@cue)

      {:ok, training} = Drills.advance(answer)
      assert submit!(training, "right").state == :done
      assert Attempts.day_score(@cue, @day) == 0
      refute @cue in Drills.queue(now: @noon).items
    end

    test "não reconhecida na retomada: marca interna, e o item sai" do
      walk(["wrong"])
      done = start!() |> submit!("unknown")

      assert done.state == :done
      assert Session.view(done).closure == :internal_mark
      assert Session.view(done).notice == :could_not_judge
      assert Attempts.day_score(@cue, @day) == 0
      assert Attempts.not_counted_by_item(@day) == %{@cue => %{internal_mark: 1}}
      refute @cue in Drills.queue(now: @noon).items
    end

    test "divergência na retomada: marca interna, sem pedido de repetição" do
      walk(["wrong"])
      done = start!() |> submit!("right|wrong")

      assert done.state == :done
      assert Session.view(done).closure == :internal_mark
      assert Attempts.support_summary(@cue, @day).repeat_requests == 0
    end

    test "os pedidos e as não reconhecidas continuam vindo do histórico" do
      lost = walk(["unknown", "right|wrong", "wrong"])
      resumed = start!()

      assert resumed.not_recognized == 1
      assert resumed.repeats == 1
      assert resumed == lost
    end

    test "autocorreção depois da retomada e a seguinte errada vão ao passo 3" do
      walk(["wrong"])

      next = start!() |> submit!("right", self_corrected: true)
      assert next.state == :self_corrected
      assert submit!(next, "wrong").state == :answer
    end

    test "duas perdas seguidas: a segunda já não retoma, porque a última é outra" do
      walk(["wrong"])
      start!() |> submit!("wrong")

      assert start!().state == :prompt
      refute pending?(@cue)
    end
  end

  describe "não retoma" do
    for {name, steps} <- [
          {"certa", ["right"]},
          {"certa com autocorreção", [{"right", self_corrected: true}]},
          {"errada e certa", ["wrong", "right"]},
          {"errada e autocorreção", ["wrong", {"right", self_corrected: true}]},
          {"a segunda errada, no passo 3", ["wrong", "wrong"]},
          {"a segunda errada, com a tela do treino", ["wrong", "wrong", :advance]},
          {"a segunda errada e o treino", ["wrong", "wrong", :advance, "right"]},
          {"a segunda errada e o treino errado", ["wrong", "wrong", :advance, "wrong"]},
          {"a marca interna, por não reconhecida", ["wrong", "unknown"]},
          {"a marca interna, por divergência", ["wrong", "right|wrong"]}
        ] do
      test "#{name}: o item já contou e sai da fila" do
        walk(unquote(Macro.escape(steps)))

        refute pending?(@cue)
        assert Attempts.pending_hint(@cue, @day) == nil
        assert %{items: [@transform, @frame, @chunk], done: 1} = Drills.queue(now: @noon)
        assert start!().state == :prompt
      end
    end

    for {name, steps} <- [
          {"Say it again", ["right|wrong"]},
          {"a primeira não reconhecida", ["unknown"]},
          {"a segunda não reconhecida", ["unknown", "unknown"]},
          {"a segunda não reconhecida e o treino", ["unknown", "unknown", :advance, "right"]},
          {"sem tentativa", []}
        ] do
      test "#{name}: nada a retomar" do
        walk(unquote(Macro.escape(steps)))

        refute pending?(@cue)
        assert start!().state == :prompt
      end
    end

    test "a última tentativa pode ser de outro tipo: vale o que veio depois da errada" do
      walk(["wrong"])

      for kind <- [:training_repeat, :end_of_day] do
        assert {:ok, _} =
                 Attempts.record_attempt(attempt_attrs(@cue, :certo, @pack, kind: kind),
                   now: @noon
                 )

        refute pending?(@cue)
      end

      assert start!().state == :prompt
    end
  end

  describe "a fila" do
    test "o item parado na dica vem na frente e não entra em done" do
      walk(["wrong"], @frame)

      assert %{items: [@frame, @cue, @transform, @chunk], done: 0, total: 4} =
               Drills.queue(now: @noon)

      assert {:ok, %Session{item_id: @frame, state: :hint}} = Drills.next_session(now: @noon)
    end

    test "vários parados: entre eles, a ordem da fila; os demais não mudam" do
      walk(["wrong"], @chunk)
      walk(["wrong"], @transform)
      walk(["right"], @cue)

      assert %{items: [@transform, @chunk, @frame], done: 1, total: 4} = Drills.queue(now: @noon)
    end

    test "depois da segunda tentativa, entra em done" do
      walk(["wrong"], @frame)
      start!(@frame) |> submit!("right")

      assert %{items: [@cue, @transform, @chunk], done: 1} = Drills.queue(now: @noon)
    end

    test "a fila só acaba depois de resolver a dica parada" do
      for item_id <- [@cue, @transform, @frame], do: walk(["right"], item_id)
      walk(["wrong"], @chunk)

      assert %{items: [@chunk], done: 3} = Drills.queue(now: @noon)
      assert {:ok, %Session{state: :hint}} = Drills.next_session(now: @noon)

      start!(@chunk) |> submit!("right")
      assert Drills.next_session(now: @noon) == :finished
    end
  end

  describe "só no mesmo dia" do
    test "no dia seguinte, o item entra normalmente, na pista" do
      walk(["rule she work"])

      assert Attempts.pending_hint(@cue, @next_day) == nil
      assert %{items: [@cue, @transform, @frame, @chunk], done: 0} = Drills.queue(now: @tomorrow)

      session = start!(@cue, now: @tomorrow)
      assert session.state == :prompt
      refute session.after_error
      assert session.attempt_id == nil
      assert Session.view(session).you == nil

      submit!(session, "right", now: @tomorrow)
      assert Attempts.day_score(@cue, @day) == 0
      assert Attempts.day_score(@cue, @next_day) == 100
    end

    test "na virada da meia-noite, a errada de ontem já não retoma" do
      before_midnight = ~U[2026-11-03 02:59:00Z]
      after_midnight = ~U[2026-11-03 03:01:00Z]

      start!(@cue, now: before_midnight) |> submit!("wrong", now: before_midnight)
      assert start!(@cue, now: before_midnight).state == :hint

      assert start!(@cue, now: after_midnight).state == :prompt
      assert %{items: [@cue | _], done: 0} = Drills.queue(now: after_midnight)
    end

    test "a última tentativa é a do dia pedido, e não a de um dia depois" do
      walk(["wrong"])
      start!(@cue, now: @tomorrow) |> submit!("right", now: @tomorrow)

      assert %Attempt{practiced_on: @day} = Attempts.pending_hint(@cue, @day)
      assert Attempts.pending_hint(@cue, @next_day) == nil
    end

    test "a primeira errada de hoje retoma, mesmo com a errada de ontem no histórico" do
      walk(["wrong"])

      today = start!(@cue, now: @tomorrow) |> submit!("wrong", now: @tomorrow)
      assert today.state == :hint

      assert start!(@cue, now: @tomorrow) == today
      assert %{items: [@cue | _], done: 0} = Drills.queue(now: @tomorrow)
      assert Attempts.day_score(@cue, @next_day) == 0
    end

    test "limite conhecido: a segunda errada logo depois da meia-noite parece a primeira do dia" do
      before_midnight = ~U[2026-11-03 02:59:00Z]
      after_midnight = ~U[2026-11-03 03:01:00Z]

      session = start!(@cue, now: before_midnight) |> submit!("wrong", now: before_midnight)
      assert submit!(session, "wrong", now: after_midnight).state == :answer

      # A tentativa não guarda after_error, e o dia novo só tem esta errada.
      assert start!(@cue, now: after_midnight).state == :hint
    end
  end

  describe "uma carga no meio do dia" do
    test "a tentativa de outra carga não retoma: conta como já feita, fora da fila", %{root: root} do
      walk(["wrong"])

      assert {:ok, %{status: :loaded}} =
               Content.load_pack(write_pack(root, "2026.01.02-1", rich_content()))

      assert Attempts.pending_hint(@cue, @day) == nil
      refute pending?(@cue)
      assert %{items: [@transform, @frame, @chunk], done: 1, total: 4} = Drills.queue(now: @noon)
      assert Attempts.day_score(@cue, @day) == 0

      # Um `start` direto vai à pista, e não a uma dica que pode não valer mais.
      assert start!().state == :prompt
    end

    test "o mesmo pacote de novo não é outra carga: continua retomando", %{root: root} do
      lost = walk(["wrong"])

      assert {:ok, %{status: :unchanged}} = Content.load_pack(Path.join(root, @pack))

      assert start!() == lost
    end

    test "um item que saiu do pacote não volta", %{root: root} do
      walk(["wrong"])
      content = %{rich_content() | items: [rich_item(:transform)]}

      assert {:ok, _} = Content.load_pack(write_pack(root, "2026.01.02-1", content))

      assert %{items: [@transform], total: 1} = Drills.queue(now: @noon)
      assert {:error, :retired_item} = Drills.start(@cue, now: @noon)
    end
  end
end

defmodule FluencyLab.Drills.ResumeNoPackTest do
  use FluencyLab.DataCase, async: false

  alias FluencyLab.Attempts

  test "sem pacote carregado, nada está parado na dica" do
    assert Attempts.pending_hint("T01-001", ~D[2026-11-02]) == nil
    assert Attempts.pending_hint_item_ids(~D[2026-11-02]) == MapSet.new()
  end
end
