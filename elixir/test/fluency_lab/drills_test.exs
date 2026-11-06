defmodule FluencyLab.DrillsTest do
  @moduledoc """
  O contexto, com o `Judge` no Mox e o `Speech` falso. O texto digitado escolhe o veredito: veja
  `FluencyLab.DrillsFixtures.scripted/2`. `a|b` faz as transcrições divergirem, como em
  `FluencyLab.Speech.Fake`.
  """
  use FluencyLab.DataCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import Mox

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.{Attempt, SpeechModel}
  alias FluencyLab.Content
  alias FluencyLab.Content.Card
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Settings
  alias FluencyLab.Speech
  alias FluencyLab.Speech.{Transcript, Transcription}
  alias FluencyLab.Storage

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

  defp reasons(item_id \\ @cue), do: Enum.map(attempts(item_id), & &1.not_counted_reason)

  describe "os caminhos, com a nota do dia ao final" do
    setup do
      stub_judge()
      :ok
    end

    test "certo: 100" do
      session = start!() |> submit!("right")

      assert session.state == :correct
      assert Attempts.day_score(@cue, @day) == 100
      assert summary(@cue, @day).examples_seen == 1
      assert summary(@cue, @day).hint_shown == 0

      assert advance!(session).state == :done
    end

    test "errar e depois acertar dá 50 (docs/07, item 59)" do
      step1 = start!() |> submit!("wrong")

      assert step1.state == :hint
      assert summary(@cue, @day).hint_shown == 1
      assert summary(@cue, @day).examples_seen == 0

      assert submit!(step1, "right").state == :correct
      assert Attempts.day_score(@cue, @day) == 50
      assert summary(@cue, @day).examples_seen == 1
      assert [%Attempt{tries_to_correct: nil}, %Attempt{tries_to_correct: 2}] = attempts()
    end

    test "errar duas vezes dá 0, e o treino não conta, mesmo certo" do
      answer = start!() |> submit!("wrong") |> submit!("wrong")

      assert answer.state == :answer
      assert Attempts.day_score(@cue, @day) == 0
      assert summary(@cue, @day).examples_seen == 1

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
      assert summary(@cue, @day).hint_shown == 1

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
      assert summary(@cue, @day).repeat_requests == 1
    end

    test "divergência que não muda o resultado é ignorada" do
      session = start!() |> submit!("right one|right two")

      assert session.state == :correct
      assert Attempts.day_score(@cue, @day) == 100
      assert summary(@cue, @day).repeat_requests == 0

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
      assert summary(@cue, @day).examples_seen == 1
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
      assert Repo.get!(SpeechModel, attempt.display_model_id).name == "fake"
      assert attempt.proof_model_id == attempt.display_model_id
      assert attempt.practiced_on == @day
    end

    test "a autocorreção vale 50, e a repetição seguinte conta" do
      repeated = start!() |> submit!("right", self_corrected: true)

      assert repeated.state == :self_corrected
      assert Attempts.day_score(@cue, @day) == 50
      assert [%Attempt{points: 50, self_corrected: true}] = attempts()
      assert summary(@cue, @day).examples_seen == 0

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
      assert summary(@cue, @day).discards == 1
      assert attempts() == []
      assert Attempts.day_score(@cue, @day) == nil
      assert @cue in Drills.queue(now: @noon).items

      said_again = submit!(session, "right|wrong")
      assert {:ok, ^said_again} = Drills.discard(said_again, now: @noon)
      assert summary(@cue, @day).discards == 2
      assert summary(@cue, @day).repeat_requests == 1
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
      assert summary(@cue, @day).discards == 0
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
          {:pack_mismatch,
           %{
             expected: %{version: "2026.01.01-1", content_sha256: String.duplicate("a", 64)},
             got: %{version: "2026.01.01-1", content_sha256: String.duplicate("b", 64)}
           }},
          :out_of_contract
        ] do
      test "com o Judge dando #{reason |> inspect() |> String.slice(0, 30)}, nada é gravado, e repetir depois funciona" do
        reason = unquote(Macro.escape(reason))
        session = start!()

        expect(Judge.Mock, :judge, fn _item, _answer, _version -> {:error, reason} end)

        assert {:error, {:judge, ^reason}} = submit(session, "right")
        assert attempts() == []
        assert summary(@cue, @day) == %{summary(@cue, @day) | hint_shown: 0, examples_seen: 0}

        stub_judge()
        assert submit!(session, "right").state == :correct
        assert length(attempts()) == 1
      end
    end

    test "um erro só na segunda transcrição não grava meia tentativa" do
      session = start!()
      pack = loaded_pack()

      Judge.Mock
      |> expect(:judge, fn @cue, "wrong", ^pack -> {:ok, verdict(:errado, pack)} end)
      |> expect(:judge, fn @cue, "other", ^pack -> {:error, {:unavailable, :timeout}} end)

      assert {:error, {:judge, {:unavailable, :timeout}}} = submit(session, "wrong|other")
      assert attempts() == []
      assert summary(@cue, @day).hint_shown == 0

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
      assert {:ok, %Session{pack: %{version: "2026.01.02-1"}}} = Drills.next_session(now: @noon)
    end

    test "o pacote da sessão vai ao Judge, com a versão e o content_sha256 da carga" do
      session = start!()
      pack = loaded_pack()

      assert session.pack == pack
      expect(Judge.Mock, :judge, 2, fn @cue, "right", ^pack -> {:ok, verdict(:certo, pack)} end)

      assert submit!(session, "right").state == :correct
    end

    test "uma carga entre o julgamento e a gravação: nada grava, e a sessão pede o próximo", %{
      root: root
    } do
      session = start!()
      newer = write_pack(root, "2026.01.02-1", rich_content())

      # A carga termina enquanto o Judge julga a segunda transcrição.
      stub(Judge.Mock, :judge, fn _item, answer, pack ->
        if answer == "other", do: {:ok, _} = Content.load_pack(newer)
        {:ok, scripted(answer, pack)}
      end)

      assert {:error, {:pack_changed, %{session: @pack, loaded: "2026.01.02-1"}}} =
               submit(session, "right|other")

      assert attempts() == []
      assert summary(@cue, @day).examples_seen == 0
    end

    test "um veredito de outro pacote na gravação também pede o próximo" do
      session = start!()

      for other <- ["2020.01.01-1", %{loaded_pack() | content_sha256: String.duplicate("1", 64)}] do
        stub(Judge.Mock, :judge, fn _item, _answer, _pack -> {:ok, verdict(:certo, other)} end)

        assert {:error, {:pack_changed, %{session: @pack, loaded: @pack}}} =
                 submit(session, "right")
      end

      assert attempts() == []
      assert summary(@cue, @day).examples_seen == 0
    end
  end

  describe "a resposta que não dá para conferir (docs/03, \"Gravação\")" do
    setup do
      stub_judge()
      :ok
    end

    test "longa demais: não reconhecida, com a marca too_long na revisão" do
      session = start!() |> submit!(too_long_answer())

      assert session.state == :not_recognized
      assert Session.view(session).unchecked == :too_long

      assert [attempt] = attempts()
      assert attempt.result == :nao_reconhecido
      assert attempt.not_counted_reason == :not_recognized
      assert attempt.review == [:nao_reconhecido, :too_long]
      assert attempt.hits == []
      assert Attempts.day_score(@cue, @day) == nil
    end

    test "uma palavra que não é fala: não reconhecida, com a marca not_speech" do
      session = start!() |> submit!("I need #{not_speech_answer()}")

      assert Session.view(session).unchecked == :not_speech
      assert [%Attempt{review: [:nao_reconhecido, :not_speech]}] = attempts()
    end

    test "o veredito leva o pacote da sessão, e a gravação o confere como qualquer outro" do
      session = start!()
      pack = loaded_pack()

      expect(Judge.Mock, :judge, 2, fn @cue, _answer, ^pack -> {:error, :answer_too_long} end)

      assert submit!(session, "long").state == :not_recognized
      assert [%Attempt{content_load_id: load_id}] = attempts()
      assert load_id == Content.current_load().id
    end

    test "por transcrição: se só uma passou do limite, as duas divergem" do
      session = start!() |> submit!("#{too_long_answer()}|right")

      assert session.state == :say_again
      assert [attempt] = attempts()
      assert {attempt.display_result, attempt.proof_result} == {:nao_reconhecido, :certo}
      assert attempt.result == :divergente
      assert attempt.review == [:nao_reconhecido, :too_long]
    end

    test "as duas não reconhecidas, uma só pela marca: a marca vale para a tela" do
      session = start!() |> submit!("unknown|#{not_speech_answer()}")

      assert Session.view(session).unchecked == :not_speech
      assert [%Attempt{review: [:nao_reconhecido, :not_speech]}] = attempts()
    end

    test "a segunda não reconhecida também mostra a marca, e a seguinte não a herda" do
      session = start!() |> submit!("unknown")
      assert Session.view(session).unchecked == nil

      again = submit!(session, too_long_answer())
      assert again.state == :not_recognized_again
      assert Session.view(again).unchecked == :too_long

      training = advance!(again)
      assert Session.view(training).unchecked == nil
    end

    test "depois de um erro, vira a marca interna, com a marca entre os motivos" do
      session = start!() |> submit!("wrong") |> submit!(too_long_answer())

      assert session.state == :done
      assert Session.view(session).notice == :could_not_judge

      assert [_wrong, attempt] = attempts()
      assert attempt.not_counted_reason == :internal_mark
      assert attempt.review == [:nao_reconhecido, :too_long]
    end

    test "o resto do pedido inválido continua erro, com uma linha de log sem o texto" do
      session = start!()
      stub(Judge.Mock, :judge, fn _item, _answer, _pack -> {:error, :invalid_request} end)

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          assert {:error, {:judge, :invalid_request}} = submit(session, "xqzrespostasecreta")
        end)

      assert log =~ "drills: the judge refused the request for #{@cue} as invalid"
      refute log =~ "xqzrespostasecreta"
      assert attempts() == []
    end

    test "os outros erros do Judge continuam erro, sem log" do
      session = start!()

      for reason <- [:unknown_item, :out_of_contract, {:unavailable, :timeout}] do
        stub(Judge.Mock, :judge, fn _item, _answer, _pack -> {:error, reason} end)

        log =
          ExUnit.CaptureLog.capture_log(fn ->
            assert {:error, {:judge, ^reason}} = submit(session, "right")
          end)

        assert log == ""
      end

      assert attempts() == []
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

    defp speech_says(origin, proof_model \\ nil) do
      expect(Speech.Mock, :transcribe, fn {:typed, text} ->
        model = "#{origin}-model"

        {:ok,
         %Transcription{
           origin: origin,
           display: %Transcript{model: model, text: text},
           proof: %Transcript{model: proof_model || model, text: text}
         }}
      end)
    end

    test "o modelo e a origem do Speech ficam na tentativa" do
      speech_says(:fake)
      start!() |> submit!("right")

      assert [%Attempt{speech_origin: :fake} = attempt] = attempts()
      assert %SpeechModel{name: "fake-model"} = Repo.get!(SpeechModel, attempt.display_model_id)
      assert attempt.proof_model_id == attempt.display_model_id
    end

    test "com dois modelos, a tentativa aponta os dois" do
      speech_says(:fake, "ctc")
      start!() |> submit!("right")

      assert [%Attempt{} = attempt] = attempts()
      assert Repo.get!(SpeechModel, attempt.display_model_id).name == "fake-model"
      assert Repo.get!(SpeechModel, attempt.proof_model_id).name == "ctc"
    end

    test "uma transcrição de voz sem a gravação não é gravada: nada grava, e a sessão não anda" do
      expect(Speech.Mock, :transcribe, fn {:typed, text} -> {:ok, voiced(text)} end)
      session = start!()

      assert {:error, {:record, {:invalid, [:recording]}}} = submit(session, "right")
      assert attempts() == []
    end

    test "o banco recusa a mistura: nada grava, e a sessão não anda" do
      assert {:ok, _} =
               Attempts.record_attempt(
                 attempt_attrs(@frame, :certo, loaded_pack(), speech_origin: :local),
                 now: @noon
               )

      speech_says(:fake)
      session = start!()

      assert {:error, {:record, {:database, message}}} = submit(session, "wrong")
      assert message =~ "outra origem"
      assert attempts() == []
      assert summary(@cue, @day).hint_shown == 0
    end
  end

  describe "a voz: a tentativa e o áudio entram juntos, ou nenhum (docs/08, \"A voz na tentativa\")" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Speech)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
      Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
      stub_judge()

      # O áudio de toda tentativa aqui vira a transcrição `said`, do serviço, com a duração dele.
      %{audio: FluencyLab.RecordingsFixtures.audio("drills")}
    end

    defp heard(said) do
      expect(Speech.Mock, :transcribe, fn {:audio, %FluencyLab.Audio{} = audio} ->
        {:ok, voiced(said, nil, duration_ms: audio.duration_ms)}
      end)
    end

    defp speak(session, audio, opts \\ []) do
      Drills.submit(session, {:audio, audio}, Keyword.put_new(opts, :now, @noon))
    end

    test "o FLAC sobe para a chave da tentativa, dentro da transação, antes do commit", %{
      audio: audio
    } do
      heard("right")
      test = self()

      expect(Storage.Mock, :put, fn key, flac ->
        assert Repo.in_transaction?()
        assert flac == audio.flac
        send(test, {:put, key})
        :ok
      end)

      assert {:ok, %Session{state: :correct} = next} = speak(start!(), audio)

      assert [%Attempt{} = attempt] = attempts()
      assert next.attempt_id == attempt.id
      assert attempt.audio_sha256 == audio.sha256
      assert attempt.audio_duration_ms == 1500
      assert_received {:put, key}
      assert key == "attempts/2026-11/#{@cue}/#{attempt.id}.flac"
    end

    test "o S3 recusa: nada fica, nada se apaga, e a sessão não anda", %{audio: audio} do
      heard("wrong")
      expect(Storage.Mock, :put, fn _key, _flac -> {:error, {:status, 400}} end)
      deny(Storage.Mock, :delete, 1)
      session = start!()

      assert speak(session, audio) == {:error, {:record, {:storage, {:status, 400}}}}
      assert attempts() == []
      assert summary(@cue, @day).hint_shown == 0

      # Repetir com a mesma sessão funciona.
      heard("wrong")
      expect(Storage.Mock, :put, fn _key, _flac -> :ok end)
      assert {:ok, %Session{state: :hint}} = speak(session, audio)
    end

    test "o tempo esgotado no envio: desfaz e apaga a chave pelo apagar protegido", %{
      audio: audio
    } do
      heard("right")
      test = self()

      expect(Storage.Mock, :put, fn key, _flac ->
        send(test, {:put, key})
        {:error, {:unavailable, :timeout}}
      end)

      expect(Storage.Mock, :delete, fn key ->
        # Já desfeita, a tentativa não reclama a chave.
        assert attempts() == []
        send(test, {:delete, key})
        :ok
      end)

      assert speak(start!(), audio) == {:error, {:record, {:storage, {:unavailable, :timeout}}}}
      assert_received {:put, key}
      assert_received {:delete, ^key}
      assert attempts() == []
    end

    test "uma falha depois de um envio bom, como o commit, não apaga o objeto: fica para a subida",
         %{
           audio: audio
         } do
      heard("right")
      expect(Storage.Mock, :put, fn _key, _flac -> Repo.rollback(:commit_failed) end)
      deny(Storage.Mock, :delete, 1)

      assert speak(start!(), audio) == {:error, {:record, :commit_failed}}
      assert attempts() == []
    end

    test "a sessão desatualizada ou outro pacote não chegam ao S3", %{audio: audio} do
      session = start!()

      # Outra aba grava o mesmo item: é o único envio que chega ao S3.
      heard("wrong")
      expect(Storage.Mock, :put, 1, fn _key, _flac -> :ok end)
      assert {:ok, _} = speak(start!(), audio)

      heard("right")
      assert speak(session, audio) == {:error, {:stale_session, :item_changed}}

      stub(Judge.Mock, :judge, fn _item, _answer, _pack ->
        {:ok, verdict(:certo, "2020.01.01-1")}
      end)

      heard("right")
      assert {:error, {:pack_changed, _}} = speak(start!(@frame), audio)
    end

    test "o texto digitado não tem gravação: nada vai ao S3" do
      deny(Storage.Mock, :put, 2)
      expect(Speech.Mock, :transcribe, fn {:typed, text} -> {:ok, typed(text)} end)

      assert {:ok, _} = submit(start!(), "right")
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
      assert summary(@cue, @day).hint_shown == 1
    end

    test "o botão PT traz a regra completa, e conta" do
      session = start!() |> submit!("rule she work")

      assert {:ok, ["rule_pt R-B"]} = Drills.open_pt(session, now: @noon)
      assert summary(@cue, @day).pt_opened == 1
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

      assert summary(@cue, @day).pt_opened == 0
    end

    test "a ficha aberta pelo feedback conta, e a da barra lateral não" do
      session = start!() |> submit!("right")

      assert {:ok, %Card{contraction: "I'm"}} = Drills.open_card(session, "I'm", now: @noon)
      assert summary(@cue, @day).card_opened == 1

      assert %Card{contraction: "I'm"} = Content.get_card("I'm")
      assert summary(@cue, @day).card_opened == 1
    end

    test "ficha desconhecida ou sem feedback na tela são recusadas" do
      assert {:error, :no_feedback} = Drills.open_card(start!(), "I'm")

      session = start!() |> submit!("right")
      assert {:error, :unknown_card} = Drills.open_card(session, "xyz")
      assert summary(@cue, @day).card_opened == 0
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

    test "a sessão aberta às 23:58 não grava às 00:01: nada entra, e o item recomeça no dia novo" do
      session = start!(@cue, now: ~U[2026-11-03 02:58:00Z])

      assert {:error, {:stale_session, :day_changed}} =
               submit(session, "right", now: ~U[2026-11-03 03:01:00Z])

      assert attempts() == []

      assert {:ok, %Session{item_id: @cue, state: :prompt, day: @day_two}} =
               Drills.next_session(now: ~U[2026-11-03 03:01:00Z])
    end

    test "depois de um erro, a tentativa de ontem fica no dia dela, e a seguinte não entra no dia novo" do
      session = start!(@cue, now: @before) |> submit!("wrong", now: @before)

      assert {:error, {:stale_session, :day_changed}} =
               submit(session, "right", now: @after_midnight)

      assert Attempts.day_score(@cue, @day_one) == 0
      assert Attempts.day_score(@cue, @day_two) == nil
      assert Enum.map(attempts(), & &1.practiced_on) == [@day_one]

      # Pelo drill, a segunda errada logo depois da meia-noite não parece mais a primeira do dia.
      assert start!(@cue, now: @after_midnight).state == :prompt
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

    test "a não reconhecida de ontem não conta no dia novo: o item recomeça sem ela" do
      session = start!(@cue, now: @before) |> submit!("unknown", now: @before)

      assert {:error, {:stale_session, :day_changed}} =
               submit(session, "unknown", now: @after_midnight)

      assert @cue in Drills.queue(now: @after_midnight).items
      assert {:ok, %Session{not_recognized: 0}} = Drills.start(@cue, now: @after_midnight)
    end
  end

  describe "a sessão desatualizada: outra aba ou outro aparelho no mesmo item" do
    setup do
      stub_judge()
      :ok
    end

    test "duas sessões no mesmo item: uma acerta, e a outra, que erra depois, não grava" do
      one = start!()
      other = start!()

      assert submit!(one, "right").state == :correct

      assert {:error, {:stale_session, :item_changed}} = submit(other, "wrong")
      assert [%Attempt{result: :certo}] = attempts()
      assert Attempts.day_score(@cue, @day) == 100
      assert Attempts.pending_hint(@cue, @day) == nil
      refute @cue in Drills.queue(now: @noon).items
    end

    test "uma erra, e a outra, ainda na pista, não grava: reaberta, ela volta à dica da primeira" do
      one = start!()
      other = start!()
      lost = submit!(one, "wrong")

      assert {:error, {:stale_session, :item_changed}} = submit(other, "right")
      assert length(attempts()) == 1
      assert Attempts.day_score(@cue, @day) == 0
      assert start!() == lost
    end

    test "a sessão que grava continua em dia: a tentativa dela é a última que ela conhece" do
      session = start!() |> submit!("right|wrong") |> submit!("wrong")

      assert session.seen_attempt_id == List.last(attempts()).id
      assert submit!(session, "right").state == :correct
      assert Attempts.day_score(@cue, @day) == 50
    end

    test "o descarte não é tentativa: não desatualiza a outra sessão" do
      one = start!()
      other = start!()

      assert {:ok, _} = Drills.discard(one, now: @noon)
      assert submit!(other, "right").state == :correct
    end

    test "uma tentativa de outro item, ou de outro dia, não desatualiza a sessão" do
      session = start!()

      start!(@transform) |> submit!("right")

      start!(@cue, now: ~U[2026-11-01 15:00:00Z])
      |> submit!("wrong", now: ~U[2026-11-01 15:00:00Z])

      assert submit!(session, "right").state == :correct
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
    assert {:ok, _} =
             Attempts.record_attempt(attempt_attrs(item_id, result, loaded_pack()), now: @noon)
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
