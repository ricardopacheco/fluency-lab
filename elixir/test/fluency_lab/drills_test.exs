defmodule FluencyLab.DrillsTest do
  @moduledoc """
  O contexto, com o `Judge` no Mox e o `Speech` falso. O texto digitado escolhe o veredito: veja
  `scripted/2`. `a|b` faz as transcrições divergirem, como em `FluencyLab.Speech.Fake`.
  """
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import Mox

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content
  alias FluencyLab.Content.Card
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Settings
  alias FluencyLab.Speech
  alias FluencyLab.Speech.Transcription

  @pack "2026.01.01-1"
  @cue "T01-001"
  @transform "T01-002"
  @frame "T01-003"
  @chunk "T01-004"
  # Meio-dia em São Paulo.
  @noon ~U[2026-11-02 15:00:00Z]
  @day ~D[2026-11-02]

  setup :verify_on_exit!

  setup do
    previous = Application.fetch_env!(:fluency_lab, Attempts.Clock)
    Application.put_env(:fluency_lab, Attempts.Clock, timezone: "America/Sao_Paulo")
    on_exit(fn -> Application.put_env(:fluency_lab, Attempts.Clock, previous) end)

    root = packs_root()
    assert {:ok, %{status: :loaded}} = Content.load_pack(write_pack(root, @pack, rich_content()))

    %{root: root}
  end

  defp scripted("right" <> _, version), do: verdict(:certo, version)
  defp scripted("rule" <> _ = said, version), do: rule_verdict(said, "R-B", version)

  defp scripted("yes, i'm" = said, version),
    do: rule_verdict(said, "P-CONTRACTIONS", version)

  defp scripted("wrong" <> _, version), do: verdict(:errado, version)

  defp scripted(_unknown, version),
    do: verdict(:nao_reconhecido, version, review: [:nao_reconhecido])

  defp rule_verdict(said, rule_id, version) do
    verdict(:errado, version, hits: [hit(rule_id, said)])
  end

  defp stub_judge do
    stub(Judge.Mock, :judge, fn _item, answer, version -> {:ok, scripted(answer, version)} end)
  end

  defp start!(item_id \\ @cue, opts \\ []) do
    assert {:ok, %Session{} = session} = Drills.start(item_id, Keyword.put_new(opts, :now, @noon))
    session
  end

  defp submit(session, text, opts \\ []) do
    Drills.submit(session, {:typed, text}, Keyword.put_new(opts, :now, @noon))
  end

  defp submit!(session, text, opts \\ []) do
    assert {:ok, %Session{} = next} = submit(session, text, opts)
    next
  end

  defp advance!(session) do
    assert {:ok, %Session{} = next} = Drills.advance(session)
    next
  end

  defp attempts(item_id \\ @cue) do
    Repo.all(from a in Attempt, where: a.item_id == ^item_id, order_by: a.id)
  end

  defp reasons(item_id \\ @cue), do: Enum.map(attempts(item_id), & &1.not_counted_reason)

  defp summary(item_id \\ @cue), do: Attempts.support_summary(item_id, @day)

  describe "os caminhos, com a nota do dia ao final" do
    setup do
      stub_judge()
      :ok
    end

    test "certo: 100" do
      session = start!() |> submit!("right")

      assert session.state == :correct
      assert Attempts.day_score(@cue, @day) == 100
      assert summary().examples_seen == 1
      assert summary().hint_shown == 0

      assert advance!(session).state == :done
    end

    test "errar e depois acertar dá 50 (docs/07, item 59)" do
      step1 = start!() |> submit!("wrong")

      assert step1.state == :hint
      assert summary().hint_shown == 1
      assert summary().examples_seen == 0

      assert submit!(step1, "right").state == :correct
      assert Attempts.day_score(@cue, @day) == 50
      assert summary().examples_seen == 1
      assert [%Attempt{tries_to_correct: nil}, %Attempt{tries_to_correct: 2}] = attempts()
    end

    test "errar duas vezes dá 0, e o treino não conta, mesmo certo" do
      answer = start!() |> submit!("wrong") |> submit!("wrong")

      assert answer.state == :answer
      assert Attempts.day_score(@cue, @day) == 0
      assert summary().examples_seen == 1

      training = advance!(answer)
      assert training.state == :training
      done = submit!(training, "right")

      assert done.state == :done
      assert Attempts.day_score(@cue, @day) == 0
      assert List.last(attempts()).kind == :training_repeat
      assert List.last(attempts()).counted == false
    end

    test "o treino errado também não conta, e encerra" do
      done =
        start!() |> submit!("wrong") |> submit!("wrong") |> advance!() |> submit!("wrong")

      assert done.state == :done
      assert Attempts.day_score(@cue, @day) == 0
      assert List.last(reasons()) == :training_repeat
    end

    test "errar e não dar para julgar: 0, marca interna e volta amanhã" do
      for {item_id, text} <- [{@cue, "unknown"}, {@frame, "right|wrong"}] do
        done = start!(item_id) |> submit!("wrong") |> submit!(text)

        assert done.state == :done
        assert Session.view(done).notice == :could_not_judge
        assert Attempts.day_score(item_id, @day) == 0
        assert reasons(item_id) == [nil, :internal_mark]
        assert Attempts.support_summary(item_id, @day).repeat_requests == 0
        refute item_id in Drills.queue(now: @noon).items
      end
    end

    test "não reconhecido e depois certo: 100, porque o primeiro não conta" do
      session = start!() |> submit!("unknown")

      assert session.state == :not_recognized
      assert Attempts.day_score(@cue, @day) == nil
      assert summary().hint_shown == 1

      submit!(session, "right")
      assert Attempts.day_score(@cue, @day) == 100
      assert reasons() == [:not_recognized, nil]
    end

    test "não reconhecido, errado e certo: 50" do
      start!() |> submit!("unknown") |> submit!("wrong") |> submit!("right")

      assert Attempts.day_score(@cue, @day) == 50
    end

    test "não reconhecido duas vezes: sem nota, bons exemplos e treino" do
      again = start!(@frame) |> submit!("unknown") |> submit!("unknown")

      assert again.state == :not_recognized_again
      assert Attempts.day_score(@frame, @day) == nil
      assert Attempts.support_summary(@frame, @day).examples_seen == 1
      assert Attempts.support_summary(@frame, @day).hint_shown == 1

      done = again |> advance!() |> submit!("right")
      assert done.state == :done
      assert Attempts.day_score(@frame, @day) == nil
      assert reasons(@frame) == [:not_recognized, :not_recognized, :training_repeat]
    end

    test "transcrição vazia é não reconhecido, em todos os tipos (docs/03)" do
      for item_id <- [@cue, @transform, @frame, @chunk] do
        assert (start!(item_id) |> submit!("")).state == :not_recognized
      end
    end

    test "divergir e depois acertar: o pedido não conta, e a seguinte vale 100" do
      said_again = start!() |> submit!("right|wrong")

      assert said_again.state == :say_again
      assert Session.view(said_again).repeat == %{request: 1, limit: 3}

      submit!(said_again, "right")
      assert Attempts.day_score(@cue, @day) == 100
      assert summary().repeat_requests == 1
    end

    test "divergência que não muda o resultado é ignorada" do
      session = start!() |> submit!("right one|right two")

      assert session.state == :correct
      assert Attempts.day_score(@cue, @day) == 100
      assert summary().repeat_requests == 0

      assert [%Attempt{display_transcript: "right one", proof_transcript: "right two"}] =
               attempts()
    end

    test "o limite vem do Settings: 3 pedidos e 4 gravações" do
      done =
        Enum.reduce(1..3, start!(), fn request, session ->
          next = submit!(session, "right|wrong")
          assert Session.view(next).repeat == %{request: request, limit: 3}
          next
        end)
        |> submit!("right|wrong")

      assert done.state == :not_understood
      assert Attempts.day_score(@cue, @day) == nil
      assert reasons() == [:repeat_request, :repeat_request, :repeat_request, :not_understood]
      assert List.last(attempts()).result == :nao_entendido
      assert summary().examples_seen == 1
      refute @cue in Drills.queue(now: @noon).items

      assert (done |> advance!() |> submit!("right")).state == :done
      assert Attempts.day_score(@cue, @day) == nil
    end

    test "outro limite no Settings vale para a sessão seguinte" do
      assert {:ok, _} = Settings.update(%{repeat_requests: 1})

      session = start!() |> submit!("right|wrong")
      assert Session.view(session).repeat == %{request: 1, limit: 1}
      assert submit!(session, "right|wrong").state == :not_understood

      assert {:ok, _} = Settings.update(%{repeat_requests: 0})
      assert (start!(@frame) |> submit!("right|wrong")).state == :not_understood
    end

    test "as palavras da dica vêm do Settings" do
      assert {:ok, _} = Settings.update(%{chunk_hint_words: 3})

      view = start!(@chunk) |> submit!("unknown") |> Session.view()
      assert view.hint == %{kind: :first_words, words: "Let me think"}
    end

    test "a versão do item, do pacote e do Settings em vigor ficam na tentativa" do
      {:ok, settings} = Settings.update(%{repeat_requests: 2})
      start!() |> submit!("right")

      assert [%Attempt{} = attempt] = attempts()
      assert attempt.settings_version_id == settings.id
      assert attempt.content_load_id == Content.current_load().id
      assert attempt.item_version_id == Content.get_item(@cue).current_version_id
      assert attempt.speech_origin == :fake
      assert attempt.speech_model == "fake"
      assert attempt.practiced_on == @day
    end

    test "a autocorreção vale 50, e a repetição seguinte conta" do
      repeated = start!() |> submit!("right", self_corrected: true)

      assert repeated.state == :self_corrected
      assert Attempts.day_score(@cue, @day) == 50
      assert [%Attempt{points: 50, self_corrected: true}] = attempts()
      assert summary().examples_seen == 0

      assert submit!(repeated, "right").state == :correct
      assert Attempts.day_score(@cue, @day) == 75
    end

    test "a autocorreção e depois um erro: média 25" do
      start!() |> submit!("right", self_corrected: true) |> submit!("wrong")

      assert Attempts.day_score(@cue, @day) == 25
    end

    test "o descarte conta só o descarte, inclusive num pedido de repetição" do
      session = start!()

      assert {:ok, ^session} = Drills.discard(session, now: @noon)
      assert summary().discards == 1
      assert attempts() == []
      assert Attempts.day_score(@cue, @day) == nil
      assert @cue in Drills.queue(now: @noon).items

      said_again = submit!(session, "right|wrong")
      assert {:ok, ^said_again} = Drills.discard(said_again, now: @noon)
      assert summary().discards == 2
      assert summary().repeat_requests == 1
    end

    test "o descarte não depende do Judge, nem de transcrever" do
      deny(Judge.Mock, :judge, 3)

      assert {:ok, _} = Drills.discard(start!(), now: @noon)
    end

    test "sem esperar gravação, nada é transcrito nem gravado" do
      correct = start!() |> submit!("right")

      assert {:error, {:invalid_event, :correct}} = submit(correct, "right")
      assert {:error, {:invalid_event, :correct}} = Drills.discard(correct, now: @noon)
      assert length(attempts()) == 1
      assert summary().discards == 0
    end
  end

  describe "a fila do dia" do
    setup %{root: root} do
      stub_judge()

      rows =
        for {type, ids} <- [
              cue_pt: ~w(A-3 A-1 A-2),
              transform: ~w(B-1),
              frame: ~w(C-1 C-2),
              chunk: ~w(D-2 D-1)
            ],
            id <- ids,
            do: rich_item(type, id)

      content = %{rich_content() | items: rows}

      assert {:ok, %{status: :loaded}} =
               Content.load_pack(write_pack(root, "2026.01.02-1", content))

      :ok
    end

    test "intercala os 4 tipos, por ID dentro de cada um, numa ordem que não muda" do
      expected = ~w(A-1 B-1 C-1 D-1 A-2 C-2 D-2 A-3)

      assert %{items: ^expected, done: 0, total: 8} = Drills.queue(now: @noon)
      assert %{items: ^expected} = Drills.queue(now: @noon)
    end

    test "pula o que já contou no dia, e a sessão seguinte é o próximo" do
      assert {:ok, %Session{item_id: "A-1"} = session} = Drills.next_session(now: @noon)
      submit!(session, "right")

      assert %{items: ~w(B-1 C-1 D-1 A-2 C-2 D-2 A-3), done: 1, total: 8} =
               Drills.queue(now: @noon)

      assert {:ok, %Session{item_id: "B-1"}} = Drills.next_session(now: @noon)
    end

    test "pula o item encerrado hoje sem tentativa contada (usuário, 2026-11-02)" do
      {:ok, _} = Settings.update(%{repeat_requests: 0})

      # Não entendido.
      start!("A-1") |> submit!("right|wrong")
      # Segunda não reconhecida.
      start!("B-1") |> submit!("unknown") |> submit!("unknown")
      # Marca interna, que vem depois de uma contada, e por isso já sairia.
      start!("C-1") |> submit!("wrong") |> submit!("unknown")

      assert Attempts.day_score("A-1", @day) == nil
      assert Attempts.day_score("B-1", @day) == nil

      assert %{items: ~w(D-1 A-2 C-2 D-2 A-3), done: 3} = Drills.queue(now: @noon)
    end

    test "a primeira não reconhecida e os pedidos não encerram: o item continua na fila" do
      start!("A-1") |> submit!("unknown")
      start!("B-1") |> submit!("right|wrong")
      {:ok, _session} = Drills.discard(start!("C-1"), now: @noon)

      assert %{items: ["A-1", "B-1", "C-1" | _], done: 0} = Drills.queue(now: @noon)
    end

    test "voltar ao item no mesmo dia não dá tentativa nem pedido novos" do
      start!("A-1") |> submit!("unknown")
      assert (start!("A-1") |> submit!("unknown")).state == :not_recognized_again

      {:ok, _} = Settings.update(%{repeat_requests: 1})
      start!("B-1") |> submit!("right|wrong")
      assert (start!("B-1") |> submit!("right|wrong")).state == :not_understood
    end

    test "o encerrado hoje volta no dia seguinte" do
      start!("A-1") |> submit!("unknown") |> submit!("unknown")
      start!("B-1") |> submit!("right")

      refute "A-1" in Drills.queue(now: @noon).items
      tomorrow = DateTime.add(@noon, 1, :day)
      assert %{items: ["A-1", "B-1" | _], done: 0} = Drills.queue(now: tomorrow)
      assert {:ok, %Session{not_recognized: 0}} = Drills.start("A-1", now: tomorrow)
    end

    test "a fila acabar é um estado" do
      for id <- Drills.queue(now: @noon).items, do: start!(id) |> submit!("right")

      assert %{items: [], done: 8, total: 8} = Drills.queue(now: @noon)
      assert Drills.next_session(now: @noon) == :finished
    end

    test "um item aposentado sai da fila", %{root: root} do
      content = %{rich_content() | items: [rich_item(:cue_pt, "A-1"), rich_item(:chunk, "D-1")]}

      assert {:ok, _} = Content.load_pack(write_pack(root, "2026.01.03-1", content))

      assert %{items: ~w(A-1 D-1), total: 2} = Drills.queue(now: @noon)
      assert {:error, :retired_item} = Drills.start("B-1", now: @noon)
      assert {:error, :unknown_item} = Drills.start("Z-9", now: @noon)
    end
  end

  describe "regra 8: sem julgamento, a sessão não anda" do
    for reason <- [
          :no_pack,
          {:unavailable, :econnrefused},
          {:pack_mismatch, %{expected: "2026.01.01-1", got: "2020.01.01-1"}},
          :out_of_contract
        ] do
      test "com o Judge dando #{inspect(reason)}, nada é gravado, e repetir depois funciona" do
        reason = unquote(Macro.escape(reason))
        session = start!()

        expect(Judge.Mock, :judge, fn _item, _answer, _version -> {:error, reason} end)

        assert {:error, {:judge, ^reason}} = submit(session, "right")
        assert attempts() == []
        assert summary() == %{summary() | hint_shown: 0, examples_seen: 0}

        stub_judge()
        assert submit!(session, "right").state == :correct
        assert length(attempts()) == 1
      end
    end

    test "um erro só na segunda transcrição não grava meia tentativa" do
      session = start!()
      version = @pack

      Judge.Mock
      |> expect(:judge, fn @cue, "wrong", ^version -> {:ok, verdict(:errado, version)} end)
      |> expect(:judge, fn @cue, "other", ^version -> {:error, {:unavailable, :timeout}} end)

      assert {:error, {:judge, {:unavailable, :timeout}}} = submit(session, "wrong|other")
      assert attempts() == []
      assert summary().hint_shown == 0

      stub_judge()
      assert submit!(session, "wrong").state == :hint
    end

    test "um pedido de repetição não se gasta quando o Judge está fora" do
      said_again = start!() |> tap(fn _ -> stub_judge() end) |> submit!("right|wrong")

      stub(Judge.Mock, :judge, fn _item, _answer, _version -> {:error, :no_pack} end)
      assert {:error, {:judge, :no_pack}} = submit(said_again, "right|wrong")

      stub_judge()
      assert Session.view(submit!(said_again, "right|wrong")).repeat.request == 2
    end

    test "uma carga passou no meio da sessão: nada é julgado, e a fila entrega o item novo", %{
      root: root
    } do
      session = start!()
      deny(Judge.Mock, :judge, 3)

      assert {:ok, _} = Content.load_pack(write_pack(root, "2026.01.02-1", rich_content()))

      assert {:error, {:pack_changed, %{session: @pack, loaded: "2026.01.02-1"}}} =
               submit(session, "right")

      assert attempts() == []
      assert {:ok, %Session{pack_version: "2026.01.02-1"}} = Drills.next_session(now: @noon)
    end

    test "um veredito de outra versão não passa da gravação" do
      session = start!()

      stub(Judge.Mock, :judge, fn _item, _answer, _version ->
        {:ok, verdict(:certo, "2020.01.01-1")}
      end)

      assert {:error, {:record, {:pack_mismatch, %{expected: @pack, got: "2020.01.01-1"}}}} =
               submit(session, "right")

      assert attempts() == []
      assert summary().examples_seen == 0
    end
  end

  describe "regra 8: sem transcrição, nada é julgado" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Speech)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
      deny(Judge.Mock, :judge, 3)
      :ok
    end

    test "como na release, sem Speech real, com o erro próprio" do
      Application.put_env(:fluency_lab, Speech, impl: Speech.NotConfigured)
      session = start!()

      assert {:error, {:speech, :not_configured}} = submit(session, "right")
      assert attempts() == []
    end

    test "o serviço fora do ar: a sessão não anda" do
      Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
      session = start!()

      expect(Speech.Mock, :transcribe, fn {:typed, "right"} ->
        {:error, {:unavailable, :timeout}}
      end)

      assert {:error, {:speech, {:unavailable, :timeout}}} = submit(session, "right")
      assert attempts() == []
    end
  end

  describe "uma transcrição de outra origem" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Speech)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
      Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
      stub_judge()
      :ok
    end

    defp speech_says(origin) do
      expect(Speech.Mock, :transcribe, fn {:typed, text} ->
        {:ok,
         %Transcription{
           display: text,
           proof: text,
           model: "#{origin}-model",
           origin: origin
         }}
      end)
    end

    test "o modelo e a origem do Speech ficam na tentativa" do
      speech_says(:local)
      start!() |> submit!("right")

      assert [%Attempt{speech_origin: :local, speech_model: "local-model"}] = attempts()
    end

    test "o banco recusa a mistura: nada grava, e a sessão não anda" do
      speech_says(:local)
      start!(@frame) |> submit!("right")

      speech_says(:fake)
      session = start!()

      assert {:error, {:record, {:database, message}}} = submit(session, "wrong")
      assert message =~ "outra origem"
      assert attempts() == []
      assert summary().hint_shown == 0
    end
  end

  describe "o apoio na tela" do
    setup do
      stub_judge()
      :ok
    end

    test "a dica mostrada fica ligada à tentativa cujo feedback a mostrou" do
      session = start!() |> submit!("wrong")

      assert session.attempt_id == hd(attempts()).id
      assert summary().hint_shown == 1
    end

    test "o botão PT traz a regra completa, e conta" do
      session = start!() |> submit!("rule she work")

      assert {:ok, ["rule_pt R-B"]} = Drills.open_pt(session, now: @noon)
      assert summary().pt_opened == 1
    end

    test "o botão PT na dica sem regra só conta, e a tela traduz a mensagem fixa" do
      session = start!(@chunk) |> submit!("unknown")

      assert {:ok, []} = Drills.open_pt(session, now: @noon)
      assert Attempts.support_summary(@chunk, @day).pt_opened == 1
    end

    test "o botão PT não existe fora da dica (docs/07, item 61)" do
      assert {:error, {:invalid_event, :prompt}} = Drills.open_pt(start!())

      assert {:error, {:invalid_event, :correct}} =
               start!() |> submit!("right") |> Drills.open_pt()

      assert summary().pt_opened == 0
    end

    test "a ficha aberta pelo feedback conta, e a da barra lateral não" do
      session = start!() |> submit!("right")

      assert {:ok, %Card{contraction: "I'm"}} = Drills.open_card(session, "I'm", now: @noon)
      assert summary().card_opened == 1

      assert %Card{contraction: "I'm"} = Content.get_card("I'm")
      assert summary().card_opened == 1
    end

    test "ficha desconhecida ou sem feedback na tela são recusadas" do
      assert {:error, :no_feedback} = Drills.open_card(start!(), "I'm")

      session = start!() |> submit!("right")
      assert {:error, :unknown_card} = Drills.open_card(session, "xyz")
      assert summary().card_opened == 0
    end

    test "a regra fixa da P-CONTRACTIONS abre a ficha, com o pacote de verdade do teste" do
      view = start!() |> submit!("yes, i'm") |> Session.view()

      assert view.hint.reminders == ["reminder P-CONTRACTIONS"]
      assert view.opens_cards == ["I'm"]
      assert view.you_contractions == ["I'm"]
    end
  end

  describe "a virada da meia-noite durante a sessão" do
    @before ~U[2026-11-03 02:59:00Z]
    @after_midnight ~U[2026-11-03 03:01:00Z]
    @day_one ~D[2026-11-02]
    @day_two ~D[2026-11-03]

    setup do
      stub_judge()
      :ok
    end

    test "cada tentativa fica no dia em que foi gravada, e a sessão segue" do
      session = start!(@cue, now: @before) |> submit!("wrong", now: @before)
      assert submit!(session, "right", now: @after_midnight).state == :correct

      assert Attempts.day_score(@cue, @day_one) == 0
      assert Attempts.day_score(@cue, @day_two) == 100
      assert Enum.map(attempts(), & &1.practiced_on) == [@day_one, @day_two]
    end

    test "a fila é a do dia novo, com o que já contou ontem de volta" do
      start!(@cue, now: @before) |> submit!("right", now: @before)
      assert %{items: [@transform, @frame, @chunk], done: 1} = Drills.queue(now: @before)

      assert %{items: [@cue, @transform, @frame, @chunk], done: 0} =
               Drills.queue(now: @after_midnight)

      assert {:ok, %Session{item_id: @cue}} = Drills.next_session(now: @after_midnight)
    end

    test "o apoio mostrado depois da meia-noite vale para o dia da tentativa" do
      session = start!(@cue, now: @before) |> submit!("rule she work", now: @before)

      assert {:ok, _} = Drills.open_pt(session, now: @after_midnight)
      assert Attempts.support_summary(@cue, @day_one).pt_opened == 1
      assert Attempts.support_summary(@cue, @day_two).pt_opened == 0
    end

    test "a segunda não reconhecida depois da meia-noite encerra a sessão, e o item está no dia novo" do
      session = start!(@cue, now: @before) |> submit!("unknown", now: @before)
      again = submit!(session, "unknown", now: @after_midnight)

      assert again.state == :not_recognized_again

      # Cada dia tem só uma não reconhecida: "volta no dia seguinte" já é o dia novo (docs/03).
      assert @cue in Drills.queue(now: @before).items
      assert @cue in Drills.queue(now: @after_midnight).items
    end
  end

  describe "not_counted_by_item/1" do
    test "por item e por motivo, só no dia pedido" do
      stub_judge()

      start!() |> submit!("unknown") |> submit!("right|wrong") |> submit!("unknown")

      assert Attempts.not_counted_by_item(@day) == %{
               @cue => %{not_recognized: 2, repeat_request: 1}
             }

      assert Attempts.not_counted_by_item(~D[2026-11-03]) == %{}
    end

    test "usa o índice do dia" do
      %{rows: rows} =
        Repo.query!(
          "EXPLAIN QUERY PLAN SELECT item_id, not_counted_reason, count(id) FROM attempts WHERE practiced_on = '2026-11-02' AND counted = 0 GROUP BY item_id, not_counted_reason"
        )

      assert Enum.map_join(rows, "\n", &List.last/1) =~ "attempts_practiced_on_item_id_index"
    end
  end
end

defmodule FluencyLab.DrillsPracticedTest do
  @moduledoc "As frases do tema na barra lateral (docs/07, item 58)."
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures

  alias FluencyLab.Attempts
  alias FluencyLab.Content
  alias FluencyLab.Drills

  @noon ~U[2026-11-02 15:00:00Z]

  setup do
    other_theme = Map.put(rich_item(:frame), "theme", "work_interview")

    content = %{
      rich_content()
      | items: [rich_item(:cue_pt), rich_item(:transform), other_theme, rich_item(:chunk)]
    }

    assert {:ok, _} = Content.load_pack(write_pack(packs_root(), pack(), content))
    :ok
  end

  defp practiced(item_id, result \\ :certo) do
    assert {:ok, _} = Attempts.record_attempt(attempt_attrs(item_id, result, pack()), now: @noon)
  end

  test "a resposta destacada dos outros itens do tema, sem o próprio e sem outro tema" do
    practiced("T01-001")
    practiced("T01-002")
    practiced("T01-003")

    assert {:ok, session} = Drills.start("T01-001", now: @noon)

    assert Drills.practiced_in_theme(session) == ["She works at home."]
  end

  test "o que não contou não é praticado, e o limite vale" do
    practiced("T01-002", :nao_reconhecido)
    practiced("T01-004")

    assert {:ok, session} = Drills.start("T01-001", now: @noon)
    assert Drills.practiced_in_theme(session) == ["Let me think about that."]

    practiced("T01-002")
    assert length(Drills.practiced_in_theme(session, 1)) == 1
  end

  test "ler não grava nada" do
    practiced("T01-002")
    assert {:ok, session} = Drills.start("T01-001", now: @noon)

    before = Attempts.support_summary("T01-002", ~D[2026-11-02])
    Drills.practiced_in_theme(session)
    assert Attempts.support_summary("T01-002", ~D[2026-11-02]) == before
  end
end

defmodule FluencyLab.DrillsNoPackTest do
  use FluencyLab.DataCase, async: false

  alias FluencyLab.Drills

  test "sem pacote carregado, não há sessão, e a fila é vazia, o que é diferente de acabar" do
    assert {:error, :no_pack} = Drills.next_session()
    assert {:error, :no_pack} = Drills.start("T01-001")
    assert %{items: [], done: 0, total: 0} = Drills.queue()
  end
end
