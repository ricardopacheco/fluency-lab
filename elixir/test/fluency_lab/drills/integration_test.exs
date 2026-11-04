defmodule FluencyLab.Drills.IntegrationTest do
  @moduledoc """
  Uma sessão por tipo de item, contra o `Judge` real, em `JUDGE_URL`, com o pacote real do repositório
  (`CONTENT_PACK` ou `tmp/packs/current`), carregado no banco de teste. A transcrição é o `Speech` falso, e a
  nota sai do `Attempts`, como na tela. Precisa do serviço com o mesmo pacote (`FluencyLab.JudgeIntegration`).
  """
  use FluencyLab.DataCase, async: false

  import FluencyLab.ContentFixtures, only: [packs_root: 0, write_pack: 3]

  import FluencyLab.DrillsFixtures,
    only: [
      attempts: 1,
      not_speech_answer: 0,
      rich_content: 0,
      rich_item: 2,
      too_long_answer: 0
    ]

  alias FluencyLab.Attempts
  alias FluencyLab.Content
  alias FluencyLab.Drills
  alias FluencyLab.Drills.Session
  alias FluencyLab.JudgeIntegration

  @moduletag :integration

  @noon ~U[2026-11-02 15:00:00Z]
  @day ~D[2026-11-02]

  setup {JudgeIntegration, :real_judge_with_disk_pack}

  defp start!(item_id) do
    assert {:ok, session} = Drills.start(item_id, now: @noon)
    session
  end

  defp submit!(session, text) do
    assert {:ok, next} = Drills.submit(session, {:typed, text}, now: @noon)
    next
  end

  defp reminder(rule_id), do: Content.get_rule(rule_id).reminder

  test "PT → EN: não reconhecida, com a dica, depois errada por regra fixa e depois certa: 50" do
    first = start!("W01-001")
    assert first.type == :cue_pt
    assert Session.view(first).prompt == %{pt: "Eu preciso dormir."}

    recognized = submit!(first, "Bananas are nice.")
    view = Session.view(recognized)
    assert view.state == :not_recognized
    assert view.hint.kind == :reminders
    assert view.hint.reminders == [reminder("R-STATE-VERBS")]
    assert Attempts.day_score("W01-001", @day) == nil

    wrong = submit!(recognized, "She need to sleep.")
    view = Session.view(wrong)
    assert view.state == :hint
    assert view.marked != []
    assert view.answer == nil
    assert view.examples == []

    correct = submit!(wrong, "I need some sleep.")
    view = Session.view(correct)
    assert view.state == :correct
    assert view.answer.text == "I need to sleep."
    refute "I need some sleep." in Enum.map(view.examples, & &1.text)
    assert Enum.any?(view.examples, &(&1.register == :informal))
    assert Attempts.day_score("W01-001", @day) == 50
  end

  test "transformação: errada duas vezes, com o passo 3 e o treino: 0" do
    first = start!("W01-026")
    assert Session.view(first).prompt == %{from: "I work at home.", cue: "(she)"}

    hint = submit!(first, "She work at home.")
    view = Session.view(hint)
    assert view.state == :hint
    assert view.you == "She work at home."

    assert view.hint == %{
             kind: :reminders,
             reminders: [reminder("R-PS-3S")],
             rule_ids: ["R-PS-3S"]
           }

    assert view.marked == ["She work"]
    assert view.answer == nil

    outside = submit!(hint, "She is working at home.")
    view = Session.view(outside)
    assert view.state == :answer
    assert view.answer.text == "She works at home."
    assert [%{id: "R-PS-3S"}] = view.rules

    assert {:ok, training} = Drills.advance(outside)
    assert submit!(training, "She works at home.").state == :done
    assert Attempts.day_score("W01-026", @day) == 0
  end

  test "transformação: a transcrição vazia é não reconhecida, e a regra fica na dica" do
    view = start!("W01-026") |> submit!("") |> Session.view()

    assert view.state == :not_recognized
    assert view.hint.reminders == [reminder("R-PS-3S")]
  end

  test "pergunta pessoal: a estrutura na não reconhecida, e o modelo no acerto: 100" do
    first = start!("W01-051")
    assert Session.view(first).prompt == %{question: "What do you do?"}

    recognized = submit!(first, "I teach English at a high school.")
    view = Session.view(recognized)
    assert view.state == :not_recognized
    assert view.hint.kind == :structure
    assert "I'm a/an [job]." in view.hint.structure

    correct = submit!(recognized, "I'm an English teacher.")
    view = Session.view(correct)
    assert view.state == :correct
    assert view.answer.text == "I'm a backend developer."
    assert view.answer.contractions == ["I'm"]
    assert view.you_contractions == ["I'm"]
    assert Attempts.day_score("W01-051", @day) == 100
  end

  test "pergunta pessoal: a segunda não reconhecida traz os bons exemplos, e o item sai da fila" do
    again = start!("W01-051") |> submit!("Bananas are nice.") |> submit!("Bananas are nice.")

    view = Session.view(again)
    assert view.state == :not_recognized_again
    assert hd(view.examples).text == "I'm a backend developer."
    assert view.returns_tomorrow
    refute "W01-051" in Drills.queue(now: @noon).items
  end

  test "frase-ponte: as primeiras palavras, as outras formas e a nota do dia: 100" do
    first = start!("W01-076")

    assert Session.view(first).prompt == %{
             situation_pt: "Você precisa de alguns segundos para pensar na resposta."
           }

    recognized = submit!(first, "Bananas are nice.")
    view = Session.view(recognized)
    assert view.state == :not_recognized
    assert view.hint == %{kind: :first_words, words: "Let me"}

    correct = submit!(recognized, "Let me think.")
    view = Session.view(correct)
    assert view.state == :correct
    assert view.answer.text == "Let me think about that for a second."
    refute "Let me think." in Enum.map(view.examples, & &1.text)
    assert Enum.all?(view.examples, &(&1.register in [:neutral, :informal, :formal]))
    assert Attempts.day_score("W01-076", @day) == 100
  end

  test "frase-ponte com reticências: a forma aparece como está no conteúdo" do
    correct = start!("W01-078") |> submit!("Just to clarify, are you asking about the budget?")

    view = Session.view(correct)
    assert view.state == :correct
    assert view.answer.text =~ "..."
  end

  test "as duas transcrições divergem de verdade: pedido de repetição e marca interna" do
    said_again = start!("W01-001") |> submit!("I need to sleep. | She need to sleep.")
    assert said_again.state == :say_again

    wrong = submit!(said_again, "She need to sleep.")
    assert wrong.state == :hint

    done = submit!(wrong, "I need to sleep. | Bananas are nice.")
    assert done.state == :done
    assert Session.view(done).closure == :internal_mark
    assert Attempts.day_score("W01-001", @day) == 0
  end

  test "a regra fixa ligada à P-CONTRACTIONS abre a ficha" do
    view = start!("W01-001") |> submit!("Yes, I'm.") |> Session.view()

    assert view.state == :hint
    assert "P-CONTRACTIONS" in view.hint.rule_ids
    assert view.opens_cards == ["I'm"]
  end

  describe "a sessão perdida depois de um primeiro erro" do
    test "reabre igual na dica, vem antes dos outros na fila, e errada e certa dá 50" do
      lost = start!("W01-026") |> submit!("She work at home.")
      assert lost.state == :hint

      assert %{items: ["W01-026" | _], done: 0} = Drills.queue(now: @noon)

      resumed = start!("W01-026")
      assert resumed == lost
      assert Session.view(resumed).marked == ["She work"]
      assert Session.view(resumed).hint.reminders == [reminder("R-PS-3S")]

      assert submit!(resumed, "She works at home.").state == :correct
      assert Attempts.day_score("W01-026", @day) == 50
      refute "W01-026" in Drills.queue(now: @noon).items
    end

    test "errada e errada dá 0, com o passo 3 e o treino, e o item sai da fila" do
      start!("W01-026") |> submit!("She work at home.")

      answer = start!("W01-026") |> submit!("She is working at home.")
      assert answer.state == :answer
      assert Session.view(answer).answer.text == "She works at home."

      assert {:ok, training} = Drills.advance(answer)
      assert submit!(training, "She works at home.").state == :done
      assert Attempts.day_score("W01-026", @day) == 0
      refute "W01-026" in Drills.queue(now: @noon).items
      assert start!("W01-026").state == :prompt
    end
  end

  describe "a resposta que não dá para conferir, com o Judge de verdade (docs/03, \"Gravação\")" do
    test "longa demais: não reconhecida, com a marca too_long" do
      session = start!("W01-001") |> submit!(too_long_answer())

      assert Session.view(session).state == :not_recognized
      assert Session.view(session).unchecked == :too_long
      assert [%{review: [:nao_reconhecido, :too_long]}] = attempts("W01-001")
    end

    test "uma palavra que não é fala: não reconhecida, com a marca not_speech" do
      session = start!("W01-001") |> submit!("I need #{not_speech_answer()}")

      assert Session.view(session).unchecked == :not_speech
      assert [%{review: [:nao_reconhecido, :not_speech]}] = attempts("W01-001")
    end

    test "só a exibição passou do limite: as duas divergem" do
      said_again = start!("W01-001") |> submit!("#{too_long_answer()}|I need to sleep.")

      assert said_again.state == :say_again
      assert [%{result: :divergente, review: [:nao_reconhecido, :too_long]}] = attempts("W01-001")
    end
  end

  describe "regra 8, com o serviço de verdade" do
    test "o serviço em outra versão do pacote: nada é julgado nem gravado, e a sessão não anda" do
      item = rich_item(:cue_pt, "W01-001")
      newer = write_pack(packs_root(), "2099.01.01-1", %{rich_content() | items: [item]})
      assert {:ok, %{status: :loaded}} = Content.load_pack(newer)

      session = start!("W01-001")

      assert {:error, {:judge, {:pack_mismatch, %{expected: expected, got: got}}}} =
               Drills.submit(session, {:typed, "I need to sleep."}, now: @noon)

      assert expected.version == "2099.01.01-1"
      assert got.version != "2099.01.01-1"
      assert Attempts.day_score("W01-001", @day) == nil
      assert Attempts.not_counted_by_item(@day) == %{}
    end

    test "o Judge fora do ar: o erro próprio, e repetir depois funciona" do
      session = start!("W01-001")
      judge_up = JudgeIntegration.judge_down!()

      result = Drills.submit(session, {:typed, "I need to sleep."}, now: @noon)
      judge_up.()

      assert {:error, {:judge, {:unavailable, _}}} = result
      assert Attempts.day_score("W01-001", @day) == nil
      assert submit!(session, "I need to sleep.").state == :correct
    end
  end
end
