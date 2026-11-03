defmodule FluencyLabWeb.DrillComponentsTest do
  @moduledoc """
  Os componentes, com o HTML como ele sai, para conferir o que o parser do LiveViewTest apaga, como um espaço
  sozinho entre duas tags. Aqui também está `:self_corrected`, a que a tela só chega com o detector de
  autocorreção (docs/07, item 61).
  """
  use ExUnit.Case, async: true

  import FluencyLab.DrillsFixtures
  import Phoenix.LiveViewTest

  alias FluencyLab.Drills.Session
  alias FluencyLabWeb.DrillComponents

  defp stage(session, overrides \\ []) do
    assigns =
      Keyword.merge(
        [view: Session.view(session), input_mode: :typed, connected: true],
        overrides
      )

    render_component(&DrillComponents.stage/1, assigns)
  end

  defp submit!(session, judged) do
    assert {:ok, next, _effects} = Session.submit(session, judged)
    next
  end

  defp text_of(html, selector) do
    html |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> LazyHTML.text()
  end

  describe ":self_corrected" do
    setup do
      session =
        :cue_pt
        |> session()
        |> submit!(judged(:certo, self_corrected: true, you: "I need... I need to sleep."))

      %{session: session}
    end

    test "o selo, a sua fala e o pedido para repetir a frase inteira", %{session: session} do
      assert session.state == :self_corrected

      html = stage(session)

      assert text_of(html, "#result") =~ "Self-corrected"
      assert text_of(html, "#you") == "I need... I need to sleep."
      assert html =~ "Now say the whole sentence, without stopping."
      assert html =~ ~s(name="answer")
    end

    test "sem resposta, sem bons exemplos e sem PT", %{session: session} do
      html = stage(session)

      refute html =~ "I gotta get some sleep."
      refute html =~ "id=\"examples\""
      refute html =~ "pt-button"
    end
  end

  describe "o texto corrido sai com os espaços certos" do
    test "a sua frase: a contração e a pontuação ficam grudadas" do
      session =
        :cue_pt
        |> session()
        |> submit!(
          judged(:errado,
            you: "Yes, I'm, she work.",
            hits: [FluencyLab.AttemptsFixtures.hit("R-A", "she work")]
          )
        )

      assert text_of(stage(session), "#you") == "Yes, I'm, she work."
    end

    test "o riscado: um espaço entre cada palavra, e nenhum antes da pontuação" do
      session =
        :transform
        |> session()
        |> submit!(judged(:errado, you: "She work at home."))
        |> submit!(judged(:errado, you: "She work at home."))

      assert session.state == :answer

      assert text_of(stage(session), "#answer-diff") == "She work works at home."
    end

    test "o par do cartão de feedback" do
      side = %{
        rich: true,
        card: nil,
        cards: [],
        practiced: [],
        page: 0,
        pages: [
          %{wrong: "He work.", right: "He works.", title: "A title", reminder: "A reminder"}
        ]
      }

      html = render_component(&DrillComponents.side_content/1, theme: "routine_home", side: side)
      text = html |> text_of("#side-feedback") |> String.replace(~r/\s+/u, " ")

      assert text =~ "He work."
      assert text =~ "He works."
      refute text =~ "1 of 1"
    end

    test "a resposta destacada, inteira" do
      session = :frame |> session() |> submit!(judged(:certo, you: "I'm a teacher."))

      assert text_of(stage(session), "#answer") == "I'm a developer."
    end
  end

  describe "o que a tela de cada estado não traz" do
    test "a dica não traz nenhuma forma" do
      session = :cue_pt |> session() |> submit!(judged(:errado))
      html = stage(session)

      for form <- ["I gotta get some sleep.", "I need to sleep.", "I need some sleep."] do
        refute html =~ form
      end
    end

    test "sem o LiveView conectado, não há formulário" do
      html = stage(session(:cue_pt), connected: false)

      refute html =~ "<form"
      refute html =~ "<input"
    end

    test "sem o LiveView conectado, a dica não traz a fala nem as fichas que saem dela" do
      session =
        :cue_pt
        |> session()
        |> submit!(
          judged(:errado,
            you: "Yes, xqz I'm",
            hits: [FluencyLab.AttemptsFixtures.hit("P-CONTRACTIONS", "Yes, xqz I'm")],
            rules: [rich_rule("P-CONTRACTIONS")]
          )
        )

      assert Session.view(session).opens_cards == ["I'm"]

      html = stage(session, connected: false)
      refute html =~ "xqz"
      refute html =~ ~s(id="you")
      refute html =~ "opens-cards"
      assert html =~ "reminder P-CONTRACTIONS"

      assert stage(session) =~ "xqz"
    end
  end

  describe "os avisos" do
    test "o erro do envio tira o aviso do Judge, para não falar duas vezes" do
      html = stage(session(:cue_pt), error: "An error", judge_warning: "A warning")

      assert html =~ "An error"
      refute html =~ "A warning"
    end
  end

  describe "theme_label/1" do
    test "os quatro temas têm rótulo próprio, e um tema novo aparece como está" do
      assert DrillComponents.theme_label("work_interview") == "Work and interviews"
      assert DrillComponents.theme_label("routine_home") == "Routine and home"
      assert DrillComponents.theme_label("people_family") == "People and family"
      assert DrillComponents.theme_label("food_weather_leisure") == "Food, weather and leisure"
      assert DrillComponents.theme_label("new_theme") == "new theme"
    end
  end
end
