defmodule FluencyLab.Drills.SessionTest do
  @moduledoc """
  Cada caminho de `prototyping/esbocos/FlowDrill.dc.html`, sem banco nem rede. Os nomes seguem o esboço.
  Se a nota e a gravação fecham, quem confere é `FluencyLab.DrillsTest`.
  """
  use ExUnit.Case, async: true

  import FluencyLab.AttemptsFixtures, only: [hit: 2]
  import FluencyLab.DrillsFixtures

  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content.Rule
  alias FluencyLab.Drills.Session
  alias FluencyLab.Drills.Session.View

  defp submit(session, result, opts \\ []) do
    assert {:ok, next, effects} = Session.submit(session, judged(result, opts))
    {next, effects}
  end

  # Só a sessão seguinte, para escrever um caminho em cadeia.
  defp go(session, result, opts \\ []) do
    {next, _effects} = submit(session, result, opts)
    next
  end

  defp advance!(session) do
    assert {:ok, next} = Session.advance(session)
    next
  end

  defp texts(forms), do: Enum.map(forms, & &1.text)

  defp diverge(session), do: submit(session, :certo, proof: :nao_reconhecido)

  describe "as duas transcrições deram o mesmo resultado" do
    test "certo nas duas vale, mesmo com textos diferentes" do
      {next, effects} = submit(session(:cue_pt), :certo)

      assert next.state == :correct

      assert effects.attempt == %{
               kind: :drill,
               after_error: false,
               not_understood: false,
               self_corrected: false
             }
    end

    test "uma divergência que não muda o resultado é ignorada: errado nas duas" do
      {next, _effects} =
        submit(session(:transform), :errado,
          hits: [hit("R-A", "she work")],
          proof_hits: [hit("R-B", "she workz")]
        )

      assert next.state == :hint
      assert Session.view(next).marked == ["she work"]
    end
  end

  describe "Say it again" do
    test "pede até o limite do Settings e conta os pedidos" do
      {first, effects} = diverge(session(:frame, repeat_requests: 2))

      assert first.state == :say_again
      assert Session.view(first).repeat == %{request: 1, limit: 2}
      assert effects.attempt.not_understood == false
      assert effects.support == []

      {second, _effects} = diverge(first)
      assert Session.view(second).repeat == %{request: 2, limit: 2}
    end

    test "depois dos pedidos: não entendido, bons exemplos e treino, e volta amanhã" do
      {said_again, _} = diverge(session(:frame, repeat_requests: 1))
      {next, effects} = diverge(said_again)

      assert next.state == :not_understood
      assert effects.attempt.not_understood == true
      assert effects.support == [:examples_seen]

      view = Session.view(next)
      assert view.closure == :not_understood
      assert view.returns_tomorrow
      assert texts(view.examples) == ["I'm a developer.", "I'm a teacher.", "I work as a nurse."]
      assert view.you == nil

      training = advance!(next)
      assert training.state == :training
      assert texts(Session.view(training).examples) == texts(view.examples)

      {done, effects} = submit(training, :certo)
      assert done.state == :done
      assert effects.attempt.kind == :training_repeat
      assert effects.attempt.not_understood == false
      assert Session.view(done).closure == :not_understood
    end

    test "com zero pedidos no Settings, a primeira divergência já é não entendido" do
      {next, effects} = diverge(session(:cue_pt, repeat_requests: 0))

      assert next.state == :not_understood
      assert effects.attempt.not_understood == true
    end

    test "depois de um pedido, a gravação seguinte conta normalmente" do
      {said_again, _} = diverge(session(:cue_pt))

      assert go(said_again, :certo).state == :correct
      assert go(said_again, :errado).state == :hint
      assert go(said_again, :nao_reconhecido).state == :not_recognized
    end

    test "os pedidos somam no item, mesmo com outra coisa no meio (até 4 gravações, docs/03)" do
      {first, _} = diverge(session(:cue_pt, repeat_requests: 2))
      recognized = go(first, :nao_reconhecido)
      {second, _} = diverge(recognized)
      assert second.state == :say_again

      {third, _} = diverge(second)
      assert third.state == :not_understood
    end
  end

  describe "Not quite, passo 1: errado" do
    test "regra fixa: a dica é o resumo da regra que disparou, e só a dica" do
      session = session(:cue_pt)

      {next, effects} =
        submit(session, :errado,
          you: "She work at home.",
          hits: [hit("R-B", "She work")],
          rules: [rich_rule("R-B")]
        )

      assert next.state == :hint
      assert next.after_error
      assert effects.support == [:hint_shown]
      assert effects.attempt.after_error == false

      view = Session.view(next)
      assert view.you == "She work at home."
      assert view.marked == ["She work"]
      assert view.hint == %{kind: :reminders, reminders: ["reminder R-B"], rule_ids: ["R-B"]}

      # A nova tentativa precisa ser de lembrar, e não de ler (docs/03).
      assert view.answer == nil
      assert view.examples == []
      assert view.rules == []
      assert view.closure == nil
    end

    test "fora da lista na transformação: o resumo das regras do item" do
      view = session(:transform) |> go(:errado, you: "She working.") |> Session.view()

      assert view.hint == %{
               kind: :reminders,
               reminders: ["reminder R-A", "reminder R-B"],
               rule_ids: ["R-A", "R-B"]
             }

      assert view.marked == []
      assert view.answer == nil
      assert view.examples == []
    end

    test "a regra que só disparou na prova entra na dica, sem trecho marcado" do
      view =
        session(:transform)
        |> go(:errado, proof_hits: [hit("R-B", "she workz")], rules: [rich_rule("R-B")])
        |> Session.view()

      assert view.hint.rule_ids == ["R-B"]
      assert view.marked == []
    end

    test "regra desconhecida não derruba: cai nas regras do item" do
      view = session(:cue_pt) |> go(:errado, hits: [hit("R-X", "span")]) |> Session.view()

      assert view.hint.rule_ids == ["R-A"]
    end

    test "duas regras e o mesmo trecho: dois resumos, um trecho" do
      view =
        session(:cue_pt)
        |> go(:errado,
          hits: [hit("R-A", "same"), hit("R-B", "same")],
          rules: [rich_rule("R-A"), rich_rule("R-B")]
        )
        |> Session.view()

      assert view.hint.reminders == ["reminder R-A", "reminder R-B"]
      assert view.marked == ["same"]
    end
  end

  describe "Acertou na nova tentativa?" do
    setup do
      %{step1: session(:cue_pt) |> go(:errado, you: "wrong")}
    end

    test "sim: acerto, com os outros bons exemplos", %{step1: step1} do
      {next, effects} = submit(step1, :certo, you: "I need some sleep.")

      assert next.state == :correct
      assert effects.attempt.after_error == true
      assert effects.support == [:examples_seen]
      assert Session.view(next).you == "I need some sleep."
    end

    test "não: passo 3, com a destacada, os bons exemplos e a regra", %{step1: step1} do
      {next, effects} =
        submit(step1, :errado,
          you: "I needs sleep.",
          hits: [hit("R-B", "I needs")],
          rules: [rich_rule("R-B")]
        )

      assert next.state == :answer
      assert effects.attempt.after_error == true
      assert effects.support == [:examples_seen]

      view = Session.view(next)
      assert view.closure == :wrong
      refute view.returns_tomorrow
      assert view.you == "I needs sleep."
      assert view.marked == ["I needs"]
      assert view.answer.text == "I need to sleep."
      assert texts(view.examples) == ["I gotta get some sleep.", "I need some sleep."]

      assert view.rules == [
               %{
                 id: "R-B",
                 title: "Title R-B",
                 reminder: "reminder R-B",
                 rule_en: "rule_en R-B",
                 wrong: [%{"wrong" => "He work.", "right" => "He works."}]
               }
             ]

      assert view.hint == nil
    end

    test "o passo 3 sem regra fixa traz as regras do item", %{step1: step1} do
      view = step1 |> go(:errado) |> Session.view()

      assert [%{id: "R-A"}] = view.rules
    end

    test "depois do passo 3, a repetição em voz alta: treino, que não conta", %{step1: step1} do
      answer = go(step1, :errado)
      training = advance!(answer)

      assert training.state == :training

      view = Session.view(training)
      assert view.answer.text == "I need to sleep."
      assert view.you == nil
      assert view.closure == :wrong

      {done, effects} = submit(training, :certo)
      assert done.state == :done
      assert effects.attempt.kind == :training_repeat
      assert effects.attempt.after_error == false
      assert effects.support == []
    end

    test "a repetição de treino errada, não reconhecida ou divergente também encerra", %{
      step1: step1
    } do
      training = step1 |> go(:errado) |> advance!()

      for result <- [:errado, :nao_reconhecido] do
        {done, effects} = submit(training, result)
        assert done.state == :done
        assert Session.view(done).closure == :wrong
        assert effects.attempt.kind == :training_repeat
      end

      {done, effects} = diverge(training)
      assert done.state == :done
      assert effects.attempt.kind == :training_repeat
    end

    test "transformação de uma forma só: sem bons exemplos, nada de examples_seen" do
      {next, effects} = session(:transform) |> go(:errado) |> submit(:errado)

      assert next.state == :answer
      assert effects.support == []
      assert Session.view(next).examples == []
    end
  end

  describe "marca interna: a nova tentativa não dá para julgar" do
    setup do
      %{step1: session(:frame) |> go(:errado, you: "wrong")}
    end

    test "não reconhecida: aviso breve, próximo item, volta amanhã, sem pedidos", %{step1: step1} do
      {next, effects} = submit(step1, :nao_reconhecido)

      assert next.state == :done
      assert effects.attempt.after_error == true
      assert effects.support == []

      view = Session.view(next)
      assert view.closure == :internal_mark
      assert view.notice == :could_not_judge
      assert view.returns_tomorrow
      assert view.examples == []
      assert view.answer == nil
    end

    test "divergente: a mesma coisa, sem nenhum pedido de repetição", %{step1: step1} do
      {next, effects} = diverge(step1)

      assert next.state == :done
      assert next.repeats == 0
      assert effects.attempt.after_error == true
      assert effects.attempt.not_understood == false
      assert Session.view(next).closure == :internal_mark
    end
  end

  describe "Form not recognized" do
    test "PT → EN: a regra do item, e a tentativa não conta" do
      {next, effects} = submit(session(:cue_pt), :nao_reconhecido, you: "I require slumber.")

      assert next.state == :not_recognized
      assert effects.support == [:hint_shown]

      view = Session.view(next)
      assert view.you == "I require slumber."
      assert view.hint == %{kind: :reminders, reminders: ["reminder R-A"], rule_ids: ["R-A"]}
      assert view.answer == nil
      assert view.examples == []
    end

    test "frase-ponte: as primeiras palavras da primeira forma, no número do Settings" do
      view = session(:chunk) |> go(:nao_reconhecido) |> Session.view()
      assert view.hint == %{kind: :first_words, words: "Let me"}

      view = session(:chunk, chunk_hint_words: 3) |> go(:nao_reconhecido) |> Session.view()
      assert view.hint == %{kind: :first_words, words: "Let me think"}
    end

    test "frase-ponte com reticências: a dica para antes delas" do
      row =
        Map.merge(rich_item(:chunk), %{
          "accepted" => ["To be honest, ..."],
          "registers" => %{"To be honest, ..." => "neutral"}
        })

      view =
        session(:chunk, item: row, chunk_hint_words: 10)
        |> go(:nao_reconhecido)
        |> Session.view()

      assert view.hint.words == "To be honest,"
    end

    test "pergunta pessoal: a estrutura do item" do
      view = session(:frame) |> go(:nao_reconhecido) |> Session.view()

      assert view.hint == %{
               kind: :structure,
               structure: ["I'm a/an [job].", "I work as a/an [job]."]
             }
    end

    test "transformação, com a transcrição vazia: a regra do item, como em PT → EN" do
      view = session(:transform) |> go(:nao_reconhecido, you: "") |> Session.view()

      assert view.state == :not_recognized
      assert view.hint.kind == :reminders
      assert view.hint.rule_ids == ["R-A", "R-B"]
    end

    test "a tentativa seguinte conta: certa, errada" do
      recognized = session(:cue_pt) |> go(:nao_reconhecido)

      assert go(recognized, :certo).state == :correct

      {hint, effects} = submit(recognized, :errado)
      assert hint.state == :hint
      assert effects.attempt.after_error == false
    end

    test "1ª vez, depois errada e não reconhecida: é marca interna, e não a segunda vez" do
      next = session(:cue_pt) |> go(:nao_reconhecido) |> go(:errado) |> go(:nao_reconhecido)

      assert next.state == :done
      assert Session.view(next).closure == :internal_mark
    end

    test "2ª vez: bons exemplos e treino, e volta amanhã" do
      {next, effects} = session(:frame) |> go(:nao_reconhecido) |> submit(:nao_reconhecido)

      assert next.state == :not_recognized_again
      assert effects.support == [:examples_seen]
      assert effects.attempt.not_understood == false

      view = Session.view(next)
      assert view.closure == :not_recognized
      assert view.returns_tomorrow
      assert texts(view.examples) == ["I'm a developer.", "I'm a teacher.", "I work as a nurse."]

      training = advance!(next)
      {done, effects} = submit(training, :nao_reconhecido)

      assert done.state == :done
      assert effects.attempt.kind == :training_repeat
      assert Session.view(done).closure == :not_recognized
    end

    test "o histórico do dia conta: voltar ao item não dá uma tentativa nova" do
      next = session(:cue_pt, history: %{not_recognized: 1}) |> go(:nao_reconhecido)

      assert next.state == :not_recognized_again

      {first, _} = diverge(session(:cue_pt, repeat_requests: 3, history: %{repeat_request: 3}))
      assert first.state == :not_understood
    end
  end

  describe "Correct" do
    test "a resposta do usuário, o modelo e as outras formas, com registro e nota" do
      {next, effects} = submit(session(:cue_pt), :certo, you: "I need to sleep")

      assert effects.support == [:examples_seen]

      view = Session.view(next)
      assert view.closure == :correct
      refute view.returns_tomorrow
      assert view.you == "I need to sleep"
      assert view.hint == nil

      assert view.answer == %{
               text: "I need to sleep.",
               register: :neutral,
               note: nil,
               contractions: []
             }

      assert view.examples == [
               %{
                 text: "I gotta get some sleep.",
                 register: :informal,
                 note: nil,
                 contractions: []
               },
               %{
                 text: "I need some sleep.",
                 register: :neutral,
                 note: "A note.",
                 contractions: []
               }
             ]

      assert %View{state: :done} = next |> advance!() |> Session.view()
    end

    test "a destacada é a primeira neutra, mesmo que a primeira aceita seja informal" do
      assert (session(:cue_pt) |> go(:certo) |> Session.view()).answer.text == "I need to sleep."
    end

    test "na pergunta pessoal, a destacada é a resposta modelo" do
      view = session(:frame) |> go(:certo, you: "I'm a teacher") |> Session.view()

      assert view.answer.text == "I'm a developer."
      assert texts(view.examples) == ["I work as a nurse."]
    end

    test "as outras formas não repetem o que o usuário disse, sem olhar caixa nem pontuação" do
      view = session(:chunk) |> go(:certo, you: "hmm let me think") |> Session.view()

      assert texts(view.examples) == ["Let me think."]
    end

    test "sem outra forma, nada de examples_seen" do
      {next, effects} = submit(session(:transform), :certo, you: "She works at home.")

      assert next.state == :correct
      assert effects.support == []
      assert Session.view(next).examples == []
    end

    test "uma forma com reticências aparece como está no conteúdo" do
      row =
        Map.merge(rich_item(:chunk), %{
          "accepted" => ["Let me think.", "So you're asking ..., right?"],
          "registers" => %{
            "Let me think." => "neutral",
            "So you're asking ..., right?" => "neutral"
          }
        })

      view = session(:chunk, item: row) |> go(:certo) |> Session.view()

      assert texts(view.examples) == ["So you're asking ..., right?"]
    end
  end

  describe "autocorreção: 50 pontos e pedido de repetição" do
    test "certa com o campo de entrada: pede a frase inteira de novo, sem bons exemplos" do
      {next, effects} =
        submit(session(:cue_pt), :certo, you: "She work, she works", self_corrected: true)

      assert next.state == :self_corrected
      assert effects.attempt.self_corrected == true
      assert effects.support == []

      view = Session.view(next)
      assert view.you == "She work, she works"
      assert view.examples == []
      assert view.answer == nil
      assert view.closure == nil
    end

    test "a repetição seguinte conta normalmente" do
      repeated = session(:cue_pt) |> go(:certo, self_corrected: true)

      assert go(repeated, :certo).state == :correct
      assert go(repeated, :errado).state == :hint
      assert go(repeated, :nao_reconhecido).state == :not_recognized
    end

    test "o campo só muda o caminho numa resposta certa" do
      assert (session(:cue_pt) |> go(:errado, self_corrected: true)).state == :hint

      {next, _} = submit(session(:cue_pt), :nao_reconhecido, self_corrected: true)
      assert next.state == :not_recognized
    end

    test "depois de um erro, a repetição errada vai ao passo 3" do
      next =
        session(:cue_pt)
        |> go(:errado)
        |> go(:certo, self_corrected: true)
        |> go(:errado)

      assert next.state == :answer
    end
  end

  describe "os eventos que não valem" do
    test "enviar ou descartar sem esperar resposta" do
      correct = session(:cue_pt) |> go(:certo)

      for state_session <- [correct, advance!(correct)] do
        state = state_session.state

        assert {:error, {:invalid_event, ^state}} = Session.submit(state_session, judged(:certo))
        assert {:error, {:invalid_event, ^state}} = Session.discard(state_session)
      end
    end

    test "avançar onde não há o que avançar" do
      assert {:error, {:invalid_event, :prompt}} = Session.advance(session(:cue_pt))

      assert {:error, {:invalid_event, :hint}} =
               session(:cue_pt) |> go(:errado) |> Session.advance()
    end

    test "o descarte não muda nada, em qualquer estado que espera gravação" do
      for session <- [
            session(:cue_pt),
            session(:cue_pt) |> go(:errado),
            session(:cue_pt) |> go(:nao_reconhecido),
            elem(diverge(session(:cue_pt)), 0),
            session(:cue_pt) |> go(:certo, self_corrected: true),
            session(:cue_pt) |> go(:errado) |> go(:errado) |> advance!()
          ] do
        assert {:ok, ^session} = Session.discard(session)
      end
    end

    test "o botão PT só na dica" do
      assert {:error, {:invalid_event, :prompt}} = Session.hint_rule_ids(session(:cue_pt))

      assert {:ok, ["R-A"]} =
               session(:cue_pt) |> go(:errado) |> Session.hint_rule_ids()

      assert {:ok, []} = session(:chunk) |> go(:nao_reconhecido) |> Session.hint_rule_ids()
      assert {:ok, []} = session(:frame) |> go(:nao_reconhecido) |> Session.hint_rule_ids()

      assert {:error, {:invalid_event, :correct}} =
               session(:cue_pt) |> go(:certo) |> Session.hint_rule_ids()

      assert {:error, {:invalid_event, :answer}} =
               session(:cue_pt) |> go(:errado) |> go(:errado) |> Session.hint_rule_ids()
    end
  end

  describe "o que fica guardado" do
    test "a fala some na troca de estado" do
      hint = session(:cue_pt) |> go(:errado, you: "first thing", hits: [hit("R-A", "first")])
      assert hint.feedback.you == "first thing"

      for next <- [
            go(hint, :nao_reconhecido),
            hint |> go(:certo, you: "second") |> advance!(),
            hint |> go(:errado, you: "second") |> advance!()
          ] do
        assert next.feedback == nil
      end

      {said_again, _} = diverge(session(:cue_pt) |> go(:nao_reconhecido, you: "first"))
      assert said_again.feedback == nil
    end

    test "a prova e os vereditos não ficam" do
      session = session(:cue_pt) |> go(:certo, you: "display")
      keys = session |> Map.from_struct() |> Map.keys()

      refute :verdict in keys
      refute :proof_verdict in keys
      refute :proof in keys
      assert session.feedback |> Map.keys() |> Enum.sort() == [:marked, :rule_ids, :you]
    end
  end

  describe "step_key/1, o id do gravador" do
    test "o item e a última tentativa que a sessão viu; sem nenhuma, 0" do
      session = session(:cue_pt)
      assert Session.step_key(session) == "#{session.item_id}-0"
      assert Session.step_key(%{session | seen_attempt_id: 41}) == "#{session.item_id}-41"
    end

    test "não muda com o estado nem com a dica, e muda com a tentativa gravada" do
      session = %{session(:cue_pt) | seen_attempt_id: 41}
      hint = go(session, :errado)

      # A transição sozinha não grava: o mesmo passo, até a tentativa entrar no banco.
      assert Session.step_key(hint) == Session.step_key(session)
      assert Session.step_key(Session.put_attempt(hint, 42)) == "#{session.item_id}-42"
    end
  end

  describe "as fichas no feedback" do
    test "as contrações da resposta, da destacada e dos exemplos viram links" do
      row =
        Map.merge(rich_item(:cue_pt), %{
          "accepted" => ["I'm gonna sleep.", "I don't sleep."],
          "registers" => %{"I'm gonna sleep." => "informal", "I don't sleep." => "neutral"}
        })

      view =
        session(:cue_pt, item: row) |> go(:certo, you: "i’m tired, DON'T ask") |> Session.view()

      assert view.you_contractions == ["I'm", "don't"]
      assert view.answer.contractions == ["don't"]
      assert [%{contractions: ["I'm", "gonna"]}] = view.examples
    end

    test "a regra fixa da P-CONTRACTIONS abre a ficha, e as outras não" do
      opens =
        session(:cue_pt)
        |> go(:errado,
          hits: [hit("P-CONTRACTIONS", "Yes, I'm")],
          rules: [rich_rule("P-CONTRACTIONS")]
        )
        |> Session.view()

      assert opens.opens_cards == ["I'm"]

      other =
        session(:cue_pt)
        |> go(:errado, hits: [hit("R-A", "Yes, I'm")])
        |> Session.view()

      assert other.opens_cards == []
    end
  end

  describe "resume_hint/3: a sessão reaberta, sem banco" do
    # Como a tentativa volta do banco: `hits` em JSON, com chaves em string.
    defp attempt(overrides \\ []) do
      struct(
        %Attempt{
          id: 7,
          display_transcript: "She work at home.",
          proof_transcript: "xqzprova",
          hits: [],
          proof_hits: []
        },
        overrides
      )
    end

    defp row(rule_id, span), do: %{"rule_id" => rule_id, "span" => span}

    defp rule_struct(row) do
      {:ok, rule} = Rule.from_pack(row)
      rule
    end

    test "fica como depois da primeira errada, com a tentativa original" do
      resumed =
        Session.resume_hint(
          session(:cue_pt),
          attempt(hits: [row("R-B", "She work"), row("R-B", "She work")]),
          [rule_struct(rich_rule("R-B"))]
        )

      assert resumed.state == :hint
      assert resumed.after_error
      assert resumed.attempt_id == 7

      original =
        session(:cue_pt)
        |> go(:errado,
          you: "She work at home.",
          hits: [hit("R-B", "She work")],
          rules: [rich_rule("R-B")]
        )

      assert Session.view(resumed) == Session.view(original)
    end

    test "a regra só da prova entra, mas o trecho dela, não, nem o texto da prova" do
      resumed =
        Session.resume_hint(
          session(:transform),
          attempt(proof_hits: [row("R-B", "xqzspan")]),
          [rule_struct(rich_rule("R-B"))]
        )

      view = Session.view(resumed)
      assert view.hint.rule_ids == ["R-B"]
      assert view.marked == []
      refute :erlang.term_to_binary(resumed) |> String.contains?("xqz")
    end

    test "regra desconhecida cai nas regras do item" do
      resumed = Session.resume_hint(session(:cue_pt), attempt(hits: [row("R-X", "x")]), [])

      assert Session.view(resumed).hint.rule_ids == ["R-A"]
    end

    test "as regras que dispararam, pelo mesmo critério da tela original" do
      assert Session.fired_rule_ids(
               attempt(hits: [row("R-A", "a")], proof_hits: [row("R-B", "b")])
             ) ==
               ["R-A"]

      assert Session.fired_rule_ids(attempt(proof_hits: [row("R-B", "b")])) == ["R-B"]
      assert Session.fired_rule_ids(attempt()) == []
    end

    test "na sessão reaberta, a nova tentativa segue o fluxo depois do erro" do
      resumed = Session.resume_hint(session(:cue_pt), attempt(), [])

      assert go(resumed, :errado).state == :answer
      assert go(resumed, :certo).state == :correct
      assert go(resumed, :nao_reconhecido).state == :done
      assert elem(diverge(resumed), 0).state == :done
    end
  end

  describe "closed_today?/1" do
    test "encerra: não entendido, marca interna e a segunda não reconhecida" do
      assert Session.closed_today?(%{not_understood: 1})
      assert Session.closed_today?(%{internal_mark: 1})
      assert Session.closed_today?(%{not_recognized: 2})
    end

    test "não encerra: a primeira não reconhecida, os pedidos, o treino" do
      refute Session.closed_today?(%{})
      refute Session.closed_today?(%{not_recognized: 1})
      refute Session.closed_today?(%{repeat_request: 3, training_repeat: 1})
    end
  end
end
