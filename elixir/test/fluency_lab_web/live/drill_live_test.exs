defmodule FluencyLabWeb.DrillLiveTest do
  @moduledoc """
  A tela, estado por estado, com o `Judge` no Mox e o `Speech` falso. O texto digitado escolhe o veredito:
  veja `FluencyLab.DrillsFixtures.scripted/2`. `a|b` faz as transcrições divergirem. `@tag items:` escolhe os
  itens do pacote.
  """
  use FluencyLabWeb.ConnCase, async: false

  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures
  import FluencyLab.DrillsFixtures
  import FluencyLabWeb.DrillLiveHelpers
  import Mox
  import Phoenix.LiveViewTest

  alias FluencyLab.Attempts
  alias FluencyLab.Content
  alias FluencyLab.Judge
  alias FluencyLab.Judge.Status
  alias FluencyLab.Speech

  @cue "T01-001"
  @transform "T01-002"
  @frame "T01-003"

  # O que nenhum item do pacote de teste mostra antes da hora.
  @cue_forms ["I gotta get some sleep.", "I need to sleep.", "I need some sleep."]

  setup :verify_on_exit!

  setup tags do
    items =
      tags
      |> Map.get(:items, [:cue_pt])
      |> Enum.map(fn
        %{} = row -> row
        type -> rich_item(type)
      end)

    content = %{rich_content() | items: items}
    root = packs_root()

    judge_pack =
      if tags[:no_pack] do
        pack_of(pack())
      else
        assert {:ok, %{status: :loaded}} = Content.load_pack(write_pack(root, pack(), content))
        loaded_pack()
      end

    stub_judge()
    stub(Judge.Mock, :health, fn -> {:ok, healthy(judge_pack)} end)

    %{root: root}
  end

  defp healthy(%{version: version, content_sha256: sha}) do
    %Status{
      status: :ok,
      pack_version: version,
      content_sha256: sha,
      judge_code_sha256: "c",
      problems: []
    }
  end

  defp today, do: Attempts.today()

  describe "a primeira resposta, em HTML puro" do
    test "mostra a pista, mas ainda sem campo: um Enter faria um GET com o texto na URL", %{
      conn: conn
    } do
      html = conn |> get(~p"/drill") |> html_response(200)

      assert html =~ "Eu preciso dormir."
      refute html =~ "<form"
      refute html =~ ~s(name="answer")
    end
  end

  describe ":prompt" do
    @describetag items: [:cue_pt, :transform, :frame, :chunk]

    test "cada tipo mostra a própria pista", %{conn: conn} do
      view = open(conn)
      html = render(view)
      assert html =~ "Say it in English"
      assert html =~ "Eu preciso dormir."
      assert html =~ "0 / 4"
      assert has_element?(view, "a", "Today")

      say(view, "right")
      primary(view)
      html = render(view)
      assert html =~ "Change the sentence"
      assert html =~ "I work at home."
      assert html =~ "(she)"
      assert html =~ "1 / 4"

      say(view, "She works at home.")
      primary(view)
      html = render(view)
      assert html =~ "Personal question"
      assert html =~ "What do you do?"
      assert html =~ "2 / 4"

      say(view, "right")
      primary(view)
      html = render(view)
      assert html =~ "What would you say?"
      assert html =~ "Você precisa de um segundo."
      assert html =~ "3 / 4"
    end

    test "o formulário não vai para a URL nem é recuperado na reconexão", %{conn: conn} do
      view = open(conn)
      form = view |> element("form[phx-submit=submit]") |> render()

      assert form =~ ~s(phx-auto-recover="ignore")
      refute form =~ "phx-change"
      refute form =~ "action="
      refute form =~ "method="
      assert form =~ ~s(autocomplete="off")
      assert has_element?(view, ~s(label.input input[name="answer"]))
    end

    test "o texto digitado não fica na URL nem em nenhuma navegação", %{conn: conn} do
      view = open(conn)
      say(view, "wrong xqz")

      refute_redirected(view)
    end
  end

  describe ":say_again e :not_understood" do
    test "o pedido diz quantos faltam, e os bons exemplos só vêm depois do último", %{conn: conn} do
      view = open(conn)

      html = say(view, "right|wrong")
      assert text_of(html, "#result") =~ "Say it again"
      assert html =~ "Sorry, could you say that again?"
      assert html =~ "Request 1 of 3. This try doesn&#39;t count."
      assert html =~ "Eu preciso dormir."
      for form <- @cue_forms, do: refute(html =~ form)

      assert say(view, "right|wrong") =~ "Request 2 of 3"
      assert say(view, "right|wrong") =~ "Request 3 of 3"

      html = say(view, "right|wrong")
      assert html =~ "Not understood"
      assert html =~ "The app couldn&#39;t make this one out."
      assert html =~ "It doesn&#39;t count, and it comes back tomorrow."
      assert text_of(html, "#examples") =~ "Good answers"
      for form <- @cue_forms, do: assert(html =~ form)
      assert summary().repeat_requests == 3

      html = primary(view)
      assert html =~ "Say one out loud"
      assert html =~ "This is practice and doesn&#39;t count."
      assert html =~ "name=\"answer\""

      html = say(view, "right")
      assert html =~ "That&#39;s all for today."
      assert Attempts.day_score(@cue, today()) == nil
    end

    @tag items: [:frame]
    test "na pergunta pessoal, o título cita a pergunta", %{conn: conn} do
      view = open(conn)
      for _ <- 1..4, do: say(view, "right|wrong")

      assert text_of(render(view), "#examples") =~ "Good answers to What do you do?"
    end
  end

  describe ":hint" do
    @describetag items: [:transform]

    test "a sua frase com o trecho marcado, a regra que disparou e só isso", %{conn: conn} do
      view = open(conn)
      html = say(view, "She work at home.")

      assert text_of(html, "#result") =~ "Not quite"
      assert text_of(html, "#you") == "She work at home."
      assert text_of(html, "#you [data-marked]") == "She work"
      assert html =~ "reminder R-B"
      refute html =~ "She works at home."
      assert summary(@transform).hint_shown == 1
    end

    test "errar e depois acertar dá 50", %{conn: conn} do
      view = open(conn)
      say(view, "She work at home.")
      html = say(view, "She works at home.")

      assert text_of(html, "#result") =~ "Correct"
      assert Attempts.day_score(@transform, today()) == 50
    end

    test "errada sem regra fixa: a dica traz as regras do item, sem marca", %{conn: conn} do
      view = open(conn)
      html = say(view, "wrong")

      assert html =~ "reminder R-A"
      assert html =~ "reminder R-B"
      refute html =~ "data-marked"
    end
  end

  describe "bons exemplos e a barra lateral nunca entregam a resposta antes da hora" do
    test "nem na pista, nem na dica, nem na não reconhecida", %{conn: conn} do
      view = open(conn)
      html = render(view)
      for form <- @cue_forms, do: refute(html =~ form)
      assert text_of(html, "#side-column") =~ "Routine and home"

      html = say(view, "unknown")
      for form <- @cue_forms, do: refute(html =~ form)
      assert text_of(html, "#side-column") =~ "Routine and home"
      refute has_element?(view, "#side-card")
      refute has_element?(view, "#examples")

      html = say(view, "wrong")
      for form <- @cue_forms, do: refute(html =~ form)
      assert text_of(html, "#side-column") =~ "Routine and home"
      refute has_element?(view, "#side-card")
      refute has_element?(view, "#side-feedback")
      refute has_element?(view, "#side-practiced")
      refute has_element?(view, "#panel-button")
    end
  end

  describe ":answer" do
    @describetag items: [:transform]

    test "o riscado e a troca, a regra e o treino", %{conn: conn} do
      view = open(conn)
      say(view, "She work at home.")
      html = say(view, "She is working at home.")

      assert text_of(html, "#result") =~ "A good answer"
      assert text_of(html, "#answer-diff [data-fix]") == "works"
      assert text_of(html, "#answer-diff [data-strike]") =~ "working"
      assert html =~ "reminder R-A"
      assert html =~ "rule_en R-A"
      assert Attempts.day_score(@transform, today()) == 0

      html = primary(view)
      assert text_of(html, "#result") =~ "Say it out loud"
      assert text_of(html, "#answer") == "She works at home."
      assert html =~ "This is practice and doesn&#39;t count."

      html = say(view, "She works at home.")
      assert html =~ "That&#39;s all for today."
      assert Attempts.day_score(@transform, today()) == 0
    end

    @tag items: [:frame]
    test "sem relação entre as frases, nada de riscar: a modelo e o que você disse", %{conn: conn} do
      view = open(conn)
      say(view, "wrong one")
      html = say(view, "wrong two")

      refute has_element?(view, "#answer-diff")
      assert text_of(html, "#answer") == "I'm a developer."
      assert text_of(html, "#you") == "wrong two"
      assert html =~ "You said"
    end

    test "os bons exemplos aparecem depois do segundo erro", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      say(view, "wrong")

      assert summary(@transform).examples_seen == 0
      refute has_element?(view, "#examples")
    end

    @tag items: [:cue_pt]
    test "com outras formas, a lista vem com o registro", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      html = say(view, "wrong")

      assert summary().examples_seen == 1
      assert text_of(html, "#answer") == "I need to sleep."
      assert text_of(html, "#examples") =~ "Informal"
      assert html =~ "I gotta get some sleep."
    end
  end

  describe ":not_recognized" do
    test "PT → EN: a mensagem e a regra do item", %{conn: conn} do
      html = conn |> open() |> say("unknown")

      assert text_of(html, "#result") =~ "Form not recognized"
      assert html =~ "reminder R-A"
      assert html =~ "This try doesn&#39;t count."
      assert Attempts.day_score(@cue, today()) == nil
    end

    @tag items: [:transform]
    test "transformação: a transcrição vazia é não reconhecida", %{conn: conn} do
      html = conn |> open() |> say("")

      assert text_of(html, "#result") =~ "Form not recognized"
      assert html =~ "reminder R-A"
    end

    @tag items: [:chunk]
    test "frase-ponte: as primeiras palavras, com as reticências da tela", %{conn: conn} do
      html = conn |> open() |> say("unknown")

      assert html =~ "Try starting with:"
      assert html =~ "Let me…"
      refute html =~ "Let me think"
    end

    @tag items: [:frame]
    test "pergunta pessoal: a estrutura", %{conn: conn} do
      html = conn |> open() |> say("unknown")

      assert html =~ "Try this structure:"
      assert html =~ "I&#39;m a/an [job]."
      assert html =~ "I work as a/an [job]."
    end

    test "a seguinte que conta vale normalmente", %{conn: conn} do
      view = open(conn)
      say(view, "unknown")
      say(view, "right")

      assert Attempts.day_score(@cue, today()) == 100
    end
  end

  describe "a resposta que não dá para conferir (docs/03, \"Gravação\")" do
    # A resposta digitada passa pelo Speech falso e chega ao Judge, que a recusa como o real recusaria.

    test "longa demais: a mensagem própria no cartão de não reconhecida, com a dica", %{
      conn: conn
    } do
      html = conn |> open() |> say(too_long_answer())

      assert text_of(html, "#result") =~ "Form not recognized"

      assert text_of(html, "#unchecked") ==
               "Too long to check. Answer in one or two sentences."

      assert html =~ "reminder R-A"
      assert html =~ "This try doesn&#39;t count."
      assert [%{review: [:nao_reconhecido, :too_long]}] = attempts()
    end

    test "uma palavra que não é fala: a outra mensagem", %{conn: conn} do
      html = conn |> open() |> say("I need #{not_speech_answer()}")

      assert text_of(html, "#unchecked") == "We couldn't check that answer. Please try again."
      assert [%{review: [:nao_reconhecido, :not_speech]}] = attempts()
    end

    test "a não reconhecida comum não tem a mensagem", %{conn: conn} do
      view = open(conn)
      say(view, "unknown")

      refute has_element?(view, "#unchecked")
    end

    test "o botão PT traduz a mensagem", %{conn: conn} do
      view = open(conn)
      say(view, too_long_answer())

      text = text_of(view |> element("#pt-button") |> render_click(), "#pt-text")

      assert text =~ "Longa demais para conferir. Responda em uma ou duas frases."
      assert text =~ "Esta tentativa não conta."
    end

    test "na segunda não reconhecida, a mensagem vem com os bons exemplos", %{conn: conn} do
      view = open(conn)
      say(view, "unknown")
      html = say(view, "I need #{not_speech_answer()}")

      assert html =~ "It doesn&#39;t count, and it comes back tomorrow."
      assert text_of(html, "#unchecked") == "We couldn't check that answer. Please try again."
      for form <- @cue_forms, do: assert(html =~ form)

      primary(view)
      refute has_element?(view, "#unchecked")
    end

    test "depois de um erro, o aviso breve de sempre", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      html = say(view, too_long_answer())

      assert text_of(html, "#drill-toast") =~ "Saved for your next review."
      refute html =~ "Too long to check."
    end
  end

  describe ":not_recognized_again" do
    test "bons exemplos, o aviso de amanhã e o treino", %{conn: conn} do
      view = open(conn)
      say(view, "unknown")
      html = say(view, "unknown")

      assert text_of(html, "#result") =~ "Form not recognized"
      assert html =~ "It doesn&#39;t count, and it comes back tomorrow."
      for form <- @cue_forms, do: assert(html =~ form)

      assert primary(view) =~ "Say one out loud"
      assert say(view, "right") =~ "That&#39;s all for today."
      assert Attempts.day_score(@cue, today()) == nil
    end
  end

  describe ":correct, :done e :finished" do
    test "a modelo destacada, o que você disse e as outras formas abaixo", %{conn: conn} do
      view = open(conn)
      html = say(view, "right now")

      assert text_of(html, "#result") =~ "Correct"
      assert text_of(html, "#answer") == "I need to sleep."
      assert text_of(html, "#you") == "right now"
      assert text_of(html, "#examples") =~ "Other ways to say it"
      assert text_of(html, "#examples") =~ "I gotta get some sleep."
      assert text_of(html, "#examples") =~ "Informal"
      assert text_of(html, "#examples") =~ "A note."
      assert Attempts.day_score(@cue, today()) == 100

      assert has_element?(view, "#primary-action", "Next")
    end

    @tag items: [
           Map.merge(rich_item(:chunk), %{
             "accepted" => ["One.", "Two.", "Three.", "Four.", "Five.", "Six."],
             "registers" => %{}
           })
         ]
    test "três formas à vista e o resto em N more ways", %{conn: conn} do
      html = conn |> open() |> say("right")

      assert text_of(html, "#examples") =~ "2 more ways"

      assert length(
               html
               |> LazyHTML.from_fragment()
               |> LazyHTML.query("[data-example]")
               |> Enum.to_list()
             ) == 5

      assert length(
               html
               |> LazyHTML.from_fragment()
               |> LazyHTML.query("details [data-example]")
               |> Enum.to_list()
             ) == 2
    end

    test "o Next leva direto ao próximo, e o fim da fila tem a própria tela", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      html = primary(view)

      assert html =~ "That&#39;s all for today."
      assert html =~ "1 of 1 items done."
      assert html =~ "1 / 1"
      refute has_element?(view, "form[phx-submit=submit]")
      assert has_element?(view, "a", "Today")
    end

    @tag items: [:cue_pt, :transform]
    test ":done sem aviso: vai para o próximo item, sem toast", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      html = primary(view)

      assert html =~ "I work at home."
      refute has_element?(view, "#drill-toast")
    end

    @tag items: [:cue_pt, :transform]
    test ":done pela marca interna: o aviso breve, sem falar dela, e o próximo item", %{
      conn: conn
    } do
      view = open(conn)
      say(view, "wrong")
      html = say(view, "unknown")

      assert text_of(html, "#drill-toast") =~ "Saved for your next review."
      assert html =~ "I work at home."
      assert Attempts.day_score(@cue, today()) == 0
      assert Attempts.not_counted_by_item(today())[@cue] == %{internal_mark: 1}

      send(view.pid, :clear_toast)
      refute render(view) =~ "Saved for your next review."
    end

    test ":done pela divergência depois de um erro", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      html = say(view, "right|wrong")

      assert text_of(html, "#drill-toast") =~ "Saved for your next review."
      assert html =~ "That&#39;s all for today."
    end
  end

  describe "sem pacote" do
    @describetag no_pack: true

    test "a tela diz o que fazer, sem campo e sem progresso de item", %{conn: conn} do
      view = open(conn)
      html = render(view)

      assert text_of(html, "#no-pack") =~ "No content is loaded yet."
      refute has_element?(view, "form")
      refute has_element?(view, "#side-column")
    end
  end

  describe "Try again antes de enviar" do
    test "conta o descarte, sem tentativa, e limpa o campo", %{conn: conn} do
      view = open(conn)
      form_before = view |> element("form[phx-submit=submit]") |> render() |> form_id()

      view |> element("#discard-button") |> render_click()

      assert summary().discards == 1
      assert attempts() == []
      assert render(view) =~ "Eu preciso dormir."

      form_after = view |> element("form[phx-submit=submit]") |> render() |> form_id()
      assert form_before != form_after
    end

    defp form_id(html) do
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("form")
      |> LazyHTML.attribute("id")
      |> hd()
    end

    test "depois da dica, o estado continua o mesmo", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")

      view |> element("#discard-button") |> render_click()
      assert has_element?(view, "#pt-button")
      assert length(attempts()) == 1
    end
  end

  describe "os erros do envio" do
    defp stub_judge_error(error) do
      stub(Judge.Mock, :judge, fn _item, _answer, _version -> {:error, error} end)
    end

    for {error, message} <- [
          {{:unavailable, :timeout}, "The judge isn&#39;t responding. Nothing was saved."},
          {:no_pack, "The judge has no content pack. Nothing was saved."},
          {{:pack_mismatch,
            %{
              expected: %{version: "2026.01.01-1", content_sha256: String.duplicate("a", 64)},
              got: %{version: "2026.01.01-1", content_sha256: String.duplicate("b", 64)}
            }}, "The judge is on another content version. Nothing was saved."},
          # :answer_too_long e :answer_not_speech viram não reconhecida, mais acima.
          {:unknown_item, "The judge couldn&#39;t judge this answer. Nothing was saved."},
          {:out_of_contract, "The judge couldn&#39;t judge this answer. Nothing was saved."}
        ] do
      @error Macro.escape(error)
      @message message
      @label error |> inspect() |> String.slice(0, 30)
      test "{:judge, #{@label}}: nada anda, nada é gravado, e repetir funciona", %{conn: conn} do
        view = open(conn)
        form_before = view |> element("form[phx-submit=submit]") |> render() |> form_id()

        stub_judge_error(@error)
        html = say(view, "right")

        assert text_of(html, "#drill-error") =~ @message |> String.replace("&#39;", "'")
        assert html =~ "Eu preciso dormir."
        assert attempts() == []
        assert Attempts.not_counted_by_item(today()) == %{}

        # O campo continua o mesmo, com o que foi digitado, para repetir.
        assert view |> element("form[phx-submit=submit]") |> render() |> form_id() == form_before

        stub_judge()

        html = say(view, "right")

        refute has_element?(view, "#drill-error")
        assert text_of(html, "#result") =~ "Correct"
        assert length(attempts()) == 1
      end
    end

    test "{:speech, motivo}: não transcreveu, e nada é gravado", %{conn: conn} do
      view = open(conn)

      previous = Application.fetch_env!(:fluency_lab, Speech)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
      Application.put_env(:fluency_lab, Speech, impl: Speech.Mock)
      stub(Speech.Mock, :transcribe, fn _input -> {:error, {:unavailable, :timeout}} end)

      html = say(view, "right")

      assert text_of(html, "#drill-error") =~ "This answer couldn't be transcribed."
      assert attempts() == []
    end

    @tag items: [:cue_pt, :transform]
    test "{:record, motivo}: recusou, e nada é gravado", %{conn: conn} do
      view = open(conn)

      # O banco recusa a mistura de origens: já há uma tentativa de voz, em outro item.
      assert {:ok, _} =
               Attempts.record_attempt(
                 attempt_attrs(@transform, :certo, loaded_pack(), speech_origin: :local)
               )

      html = say(view, "right")

      assert text_of(html, "#drill-error") =~ "This attempt couldn't be saved."
      assert html =~ "Eu preciso dormir."
      assert attempts() == []
    end

    test "{:invalid_event, estado}: um evento fora de hora não muda a tela", %{conn: conn} do
      view = open(conn)
      say(view, "right")

      ExUnit.CaptureLog.capture_log(fn ->
        html = render_submit(view, "submit", %{"answer" => "right"})
        assert text_of(html, "#drill-error") =~ "That isn't possible on this screen."
        assert html =~ "I need to sleep."
      end)

      assert length(attempts()) == 1
    end

    @tag items: [:cue_pt, :transform]
    test "{:pack_changed, _}: avisa e pede o próximo", %{conn: conn, root: root} do
      view = open(conn)

      content = %{
        rich_content()
        | items: [rich_item(:cue_pt), rich_item(:transform), rich_item(:chunk)]
      }

      assert {:ok, %{status: :loaded}} =
               Content.load_pack(write_pack(root, "2026.01.02-1", content))

      newer = loaded_pack()
      stub(Judge.Mock, :health, fn -> {:ok, healthy(newer)} end)

      html = say(view, "right")

      assert text_of(html, "#drill-toast") =~ "The content was updated, so the drill moved on."
      assert html =~ "Eu preciso dormir."
      assert attempts() == []

      # A sessão nova é da versão nova.
      assert text_of(say(view, "right"), "#result") =~ "Correct"
      assert length(attempts()) == 1
    end

    test "{:pack_changed, _} na gravação, com um veredito de outro conteúdo: o mesmo aviso", %{
      conn: conn
    } do
      view = open(conn)
      other = %{loaded_pack() | content_sha256: String.duplicate("1", 64)}
      stub(Judge.Mock, :judge, fn _item, _answer, _pack -> {:ok, verdict(:certo, other)} end)

      html = say(view, "right")

      assert text_of(html, "#drill-toast") =~ "The content was updated, so the drill moved on."
      assert attempts() == []
    end

    test "{:stale_session, :item_changed}: outra tela respondeu o item, e esta segue sem gravar",
         %{
           conn: conn
         } do
      first = open(conn)
      second = open(conn)

      assert text_of(say(first, "right"), "#result") =~ "Correct"

      html = say(second, "wrong")

      assert text_of(html, "#drill-toast") =~
               "This item was answered on another screen, so the drill moved on."

      assert html =~ "That&#39;s all for today."
      assert [%{result: :certo}] = attempts()
      assert Attempts.day_score(@cue, today()) == 100
    end

    test "{:stale_session, :day_changed}: o dia virou com a tela aberta, e nada é gravado", %{
      conn: conn
    } do
      view = open(conn)

      # A sessão foi aberta ontem: o dia que ela guarda já passou.
      :sys.replace_state(view.pid, fn state ->
        update_in(state.socket.assigns.session.day, &Date.add(&1, -1))
      end)

      html = say(view, "right")

      assert text_of(html, "#drill-toast") =~ "A new day started, so the drill moved on."
      assert html =~ "Eu preciso dormir."
      assert attempts() == []

      assert text_of(say(view, "right"), "#result") =~ "Correct"
      assert length(attempts()) == 1
    end
  end

  describe "o aviso antes de gravar" do
    for {status, message} <- [
          {{:error, {:unavailable, :econnrefused}}, "The judge isn't responding"},
          {{:error,
            {:no_pack,
             %Status{
               status: :unavailable,
               pack_version: nil,
               content_sha256: nil,
               judge_code_sha256: nil,
               problems: ["x"]
             }}}, "The judge has no content pack"},
          {{:error, :out_of_contract}, "The judge sent an unexpected reply"}
        ] do
      @status Macro.escape(status)
      @message message
      test "#{message}", %{conn: conn} do
        stub(Judge.Mock, :health, fn -> @status end)
        view = open(conn)

        assert text_of(render(view), "#judge-warning") =~ @message
        assert has_element?(view, "form[phx-submit=submit]")
      end
    end

    test "o Judge em outra versão diz as duas", %{conn: conn} do
      stub(Judge.Mock, :health, fn -> {:ok, healthy(pack_of("2020.01.01-1"))} end)
      view = open(conn)
      text = text_of(render(view), "#judge-warning")

      assert text =~ "2020.01.01-1"
      assert text =~ pack()
    end

    test "o Judge na mesma versão com outro conteúdo diz isso", %{conn: conn} do
      other = %{loaded_pack() | content_sha256: String.duplicate("1", 64)}
      stub(Judge.Mock, :health, fn -> {:ok, healthy(other)} end)
      view = open(conn)

      assert text_of(render(view), "#judge-warning") =~
               "The judge has other content under version #{pack()}"
    end

    test "Check again: o aviso some quando o Judge volta", %{conn: conn} do
      stub(Judge.Mock, :health, fn -> {:error, {:unavailable, :econnrefused}} end)
      view = open(conn)
      assert has_element?(view, "#judge-warning")

      loaded = loaded_pack()
      stub(Judge.Mock, :health, fn -> {:ok, healthy(loaded)} end)
      view |> element("#judge-warning button") |> render_click()
      refute has_element?(view, "#judge-warning")
    end

    test "um envio aceito também tira o aviso", %{conn: conn} do
      stub(Judge.Mock, :health, fn -> {:error, {:unavailable, :econnrefused}} end)
      view = open(conn)

      say(view, "unknown")
      refute has_element?(view, "#judge-warning")
    end
  end

  describe "sem Speech, como na release" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Speech)
      Application.put_env(:fluency_lab, Speech, impl: Speech.NotConfigured)
      on_exit(fn -> Application.put_env(:fluency_lab, Speech, previous) end)
      :ok
    end

    test "a tela mostra o erro próprio, e não há campo nem botão de enviar", %{conn: conn} do
      html = conn |> get(~p"/drill") |> html_response(200)
      assert html =~ "Speech isn&#39;t set up in this installation"
      refute html =~ "<form"

      view = open(conn)
      html = render(view)
      assert text_of(html, "#no-speech") =~ "Speech isn't set up in this installation"
      assert html =~ "Eu preciso dormir."
      refute has_element?(view, "form")
      refute has_element?(view, "input")
      refute has_element?(view, "#send-button")
      refute has_element?(view, "#discard-button")
    end

    test "um envio forjado recebe o mesmo erro, e nada é gravado", %{conn: conn} do
      view = open(conn)

      html = render_submit(view, "submit", %{"answer" => "right"})

      assert text_of(html, "#drill-error") =~ "Speech isn't set up in this installation"
      assert attempts() == []
    end
  end

  describe "a sessão perdida" do
    @describetag items: [:transform]

    test "o reload reabre igual na dica, sem gravar nada, e a segunda tentativa vale", %{
      conn: conn
    } do
      view = open(conn)
      original = say(view, "She work at home.")
      before = {attempts(@transform), summary(@transform)}

      # Remonta a view, como um reload ou uma reconexão.
      stop_live(view)
      again = open(conn)
      html = render(again)

      assert text_of(html, "#you") == text_of(original, "#you")
      assert text_of(html, "#you [data-marked]") == "She work"
      assert html =~ "reminder R-B"
      refute html =~ "She works at home."
      assert {attempts(@transform), summary(@transform)} == before

      html = say(again, "She works at home.")
      assert text_of(html, "#result") =~ "Correct"
      assert Attempts.day_score(@transform, today()) == 50
    end

    @tag items: [:cue_pt, :transform]
    test "a dica reaberta é o que vem, e o PT cita a tentativa original", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      primary(view)
      say(view, "wrong")
      stop_live(view)

      again = open(conn)
      assert has_element?(again, "#pt-button")
      assert render(again) =~ "I work at home."
      again |> element("#pt-button") |> render_click()

      assert summary(@transform).pt_opened == 1
      assert length(attempts(@transform)) == 1
    end

    test "um reload na pista não conta nada", %{conn: conn} do
      view = open(conn)
      stop_live(view)
      open(conn)

      assert attempts(@transform) == []
      assert attempts(@cue) == []
    end

    @tag items: [:cue_pt, :transform]
    test "um reload num item já contado vai para o próximo", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      stop_live(view)

      assert render(open(conn)) =~ "I work at home."
    end

    defp stop_live(view) do
      ref = Process.monitor(view.pid)
      Process.unlink(view.pid)
      GenServer.stop(view.pid, :normal)
      assert_receive {:DOWN, ^ref, _, _, _}, 1_000
    end
  end

  describe "o botão PT" do
    @describetag items: [:transform]

    test "na dica, traz a regra e a tradução da mensagem fixa", %{conn: conn} do
      view = open(conn)
      say(view, "She work at home.")

      refute has_element?(view, "#pt-text")
      html = view |> element("#pt-button") |> render_click()

      text = text_of(html, "#pt-text")
      assert text =~ "rule_pt R-B"
      assert text =~ "Não é bem isso"
      # O resto da tela continua em inglês.
      assert text_of(html, "#result") =~ "Not quite"
      assert summary(@transform).pt_opened == 1
    end

    test "fechar e abrir de novo não é outro apoio", %{conn: conn} do
      view = open(conn)
      say(view, "She work at home.")

      view |> element("#pt-button") |> render_click()
      view |> element("#pt-button") |> render_click()
      refute has_element?(view, "#pt-text")

      view |> element("#pt-button") |> render_click()
      assert has_element?(view, "#pt-text")
      assert summary(@transform).pt_opened == 1
    end

    @tag items: [:chunk]
    test "numa dica sem regra, só a mensagem fixa", %{conn: conn} do
      view = open(conn)
      say(view, "unknown")

      text = text_of(view |> element("#pt-button") |> render_click(), "#pt-text")

      assert text =~ "Forma não reconhecida"
      assert text =~ "Tente começar com:"
      assert text =~ "Esta tentativa não conta."
      refute text =~ "rule_pt"
    end

    test "só na dica: em nenhum outro estado", %{conn: conn} do
      view = open(conn)
      refute has_element?(view, "#pt-button")

      say(view, "She work at home.")
      assert has_element?(view, "#pt-button")

      say(view, "She is working.")
      refute has_element?(view, "#pt-button")
      refute render(view) =~ "rule_pt"

      primary(view)
      refute has_element?(view, "#pt-button")
    end

    test "no acerto e no pedido de repetição também não", %{conn: conn} do
      view = open(conn)

      say(view, "right|wrong")
      refute has_element?(view, "#pt-button")

      say(view, "She works at home.")
      refute has_element?(view, "#pt-button")
    end

    test "um PT forjado fora da dica não grava nada", %{conn: conn} do
      view = open(conn)
      say(view, "She works at home.")

      ExUnit.CaptureLog.capture_log(fn ->
        html = render_click(view, "toggle_pt", %{})
        assert text_of(html, "#drill-error") =~ "That isn't possible on this screen."
      end)

      assert summary(@transform).pt_opened == 0
    end
  end

  describe "as fichas" do
    @describetag items: [
                   Map.merge(rich_item(:frame), %{
                     "registers" => %{
                       "I'm a developer." => "neutral",
                       "I'm a teacher." => "neutral",
                       "I work as a nurse." => "neutral"
                     }
                   })
                 ]

    test "o link do feedback abre a ficha e conta", %{conn: conn} do
      view = open(conn)
      html = say(view, "right, I'm here")

      assert summary(@frame).card_opened == 0
      assert html =~ ~s(phx-value-contraction="I&#39;m")

      html = view |> element(~s(#answer a[phx-value-contraction="I'm"])) |> render_click()

      assert text_of(html, "#card-sheet") =~ "I am"
      assert text_of(html, "#card-sheet") =~ "/aɪm/"
      assert text_of(html, "#card-sheet") =~ "A warning."
      assert text_of(html, "#card-sheet") =~ "I'm tired."
      assert summary(@frame).card_opened == 1

      view |> element("#close-card") |> render_click()
      refute has_element?(view, "#card-sheet")
    end

    test "a ficha não traz PT nem áudio nesta entrega", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      html = view |> element(~s(#answer a[phx-value-contraction="I'm"])) |> render_click()

      refute text_of(html, "#card-sheet") =~ "Um aviso."
      refute html =~ "hero-play"
      refute html =~ "<audio"
    end

    test "o que se abre na barra lateral não conta", %{conn: conn} do
      view = open(conn)
      html = say(view, "right")

      # A ficha da barra lateral já vem aberta na primeira contração, sem contar.
      assert text_of(html, "#side-card") =~ "How it sounds"
      assert text_of(html, "#side-card") =~ "I'm"
      assert summary(@frame).card_opened == 0

      render_click(view, "side_card", %{"contraction" => "gonna"})
      assert text_of(render(view), "#side-card") =~ "gonna"
      assert summary(@frame).card_opened == 0
    end

    test "a regra fixa ligada à P-CONTRACTIONS oferece a ficha, e só conta se abrir", %{
      conn: conn
    } do
      view = open(conn)
      html = say(view, "Yes, I'm")

      assert text_of(html, "#opens-cards") =~ "Open the I'm card"
      refute has_element?(view, "#card-sheet")
      assert summary(@frame).card_opened == 0

      view |> element(~s(#opens-cards a[phx-value-contraction="I'm"])) |> render_click()
      assert has_element?(view, "#card-sheet")
      assert summary(@frame).card_opened == 1
    end

    test "na pista não há link de contração nem ficha", %{conn: conn} do
      view = open(conn)
      refute has_element?(view, "a[phx-value-contraction]")

      html = render_click(view, "open_card", %{"contraction" => "I'm"})
      assert text_of(html, "#drill-error") =~ "That isn't possible on this screen."
      refute has_element?(view, "#card-sheet")
    end
  end

  describe "a barra lateral" do
    @describetag items: [:cue_pt, :transform, :frame]

    test "as frases do tema já praticadas aparecem depois de responder", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      primary(view)
      html = say(view, "She works at home.")

      assert text_of(html, "#side-practiced") =~ "Also useful in this theme"
      assert text_of(html, "#side-practiced") =~ "I need to sleep."
      refute text_of(html, "#side-practiced") =~ "She works at home."
    end

    test "o cartão de feedback: pares da regra, em páginas, sem a frase da tentativa", %{
      conn: conn
    } do
      view = open(conn)
      say(view, "right")
      primary(view)
      say(view, "wrong")
      html = say(view, "wrong")

      card = text_of(html, "#side-feedback")
      assert card =~ "Sentence"
      assert card =~ "He"
      assert card =~ "work."
      assert card =~ "Corrected"
      assert card =~ "works."
      assert card =~ "reminder R-A"
      assert card =~ "1 of 2"

      html = render_click(view, "feedback_page", %{"to" => "1"})
      assert text_of(html, "#side-feedback") =~ "reminder R-B"
      assert text_of(html, "#side-feedback") =~ "2 of 2"
      assert summary(@transform).card_opened == 0
    end

    @tag items: [:transform]
    test "a frase da tentativa atual não aparece no cartão", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      say(view, "He work.")

      assert has_element?(view, "#answer-diff") or has_element?(view, "#answer")
      refute has_element?(view, "#side-feedback")
    end

    @tag items: [:cue_pt]
    test "com uma página só, o cartão fica sem os controles", %{conn: conn} do
      view = open(conn)
      say(view, "wrong")
      html = say(view, "wrong")

      assert text_of(html, "#side-feedback") =~ "reminder R-A"
      refute html =~ "1 of 1"
      refute has_element?(view, ~s(#side-feedback button[phx-click="feedback_page"]))
    end

    test "sem o cartão no acerto: ele só existe a partir do passo 3", %{conn: conn} do
      view = open(conn)
      say(view, "right")

      refute has_element?(view, "#side-feedback")
    end

    test "no tablet, abre por cima com um botão, e fecha", %{conn: conn} do
      view = open(conn)
      refute has_element?(view, "#panel-button")

      say(view, "right")
      assert has_element?(view, "#panel-button")
      refute has_element?(view, "#side-panel")

      view |> element("#panel-button") |> render_click()
      assert has_element?(view, "#side-panel")

      render_click(view, "close_panel", %{})
      refute has_element?(view, "#side-panel")
    end
  end

  describe "as três larguras (a marcação; o navegador é quem confirma)" do
    test "celular sem barra lateral, tablet por cima e desktop fixa", %{conn: conn} do
      view = open(conn)
      say(view, "right")
      view |> element("#panel-button") |> render_click()
      html = render(view)

      classes = fn selector ->
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query(selector)
        |> LazyHTML.attribute("class")
        |> hd()
      end

      # Desktop: fixa a partir de lg, com a largura do DS. Abaixo disso, some.
      assert classes.("#side-column") =~ "hidden"
      assert classes.("#side-column") =~ "lg:flex"
      assert classes.("#side-column") =~ "w-side"

      # Tablet: botão e painel só entre md e lg. No celular, nada.
      assert classes.("#panel-button") =~ "hidden"
      assert classes.("#panel-button") =~ "md:flex"
      assert classes.("#panel-button") =~ "lg:hidden"
      assert classes.("#side-panel") =~ "hidden"
      assert classes.("#side-panel") =~ "md:flex"
      assert classes.("#side-panel") =~ "lg:hidden"

      assert classes.("main") =~ "max-w-reading"
    end

    test "as margens seguem o DS, e os botões têm o tamanho de toque", %{conn: conn} do
      view = open(conn)
      html = render(view)

      assert html =~ "p-space-4"
      assert html =~ "md:p-space-5"
      assert html =~ "lg:p-space-6"
      assert view |> element("#send-button") |> render() =~ "min-h-14"
      assert view |> element("#discard-button") |> render() =~ "min-h-14"
    end
  end

  test "sem nenhum botão de áudio que não funcione", %{conn: conn} do
    view = open(conn)
    html = say(view, "right")

    refute html =~ "hero-play"
    refute html =~ "Listen"
    refute html =~ "Model"
    refute html =~ "<audio"
  end
end
