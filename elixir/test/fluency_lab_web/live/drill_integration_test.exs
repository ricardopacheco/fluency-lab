defmodule FluencyLabWeb.DrillIntegrationTest do
  @moduledoc """
  Uma sessão pela tela para cada um dos 4 tipos, contra o `Judge` real, em `JUDGE_URL`, com o pacote real do
  repositório (`tmp/packs/current`). A transcrição é o `Speech` falso, e o que a tela mostra é o conteúdo
  revisado. Precisa do serviço com o mesmo pacote.
  """
  use FluencyLabWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias FluencyLab.Attempts
  alias FluencyLab.Content
  alias FluencyLab.Judge
  alias FluencyLab.Judge.{HTTP, Status}

  @moduletag :integration

  @pack_path Path.expand("../../../../tmp/packs/current", __DIR__)

  setup do
    previous = Application.fetch_env!(:fluency_lab, Judge)
    Application.put_env(:fluency_lab, Judge, impl: HTTP)
    on_exit(fn -> Application.put_env(:fluency_lab, Judge, previous) end)

    assert {:ok, %{status: :loaded, load: load}} = Content.load_pack(@pack_path)
    assert {:ok, %Status{pack_version: judge_version}} = HTTP.health()

    assert load.version == judge_version,
           "o Judge está em #{judge_version}, e o pacote em #{load.version}"

    :ok
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, ~p"/drill")
    refute has_element?(view, "#judge-warning")
    view
  end

  defp say(view, text) do
    view |> form("form[phx-submit=submit]", %{answer: text}) |> render_submit()
  end

  defp primary(view), do: view |> element("#primary-action") |> render_click()

  defp text_of(html, selector) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  # A fila intercala os tipos: W01-001 (PT → EN), W01-026 (transformação), W01-051 (pergunta pessoal) e
  # W01-076 (frase-ponte). Para chegar a um tipo, acerta os que vêm antes.
  defp pass_cue(view) do
    assert view |> say("I need to sleep.") |> text_of("#result") =~ "Correct"
    primary(view)
  end

  defp pass_transform(view) do
    assert view |> say("She works at home.") |> text_of("#result") =~ "Correct"
    primary(view)
  end

  defp pass_frame(view) do
    assert view |> say("I'm a backend developer.") |> text_of("#result") =~ "Correct"
    primary(view)
  end

  defp today, do: Attempts.today()

  test "PT → EN: não reconhecida, depois errada por regra fixa, e depois certa: 50", %{conn: conn} do
    view = open(conn)
    assert render(view) =~ "Eu preciso dormir."

    html = say(view, "Bananas are nice.")
    assert text_of(html, "#result") =~ "Form not recognized"
    assert html =~ Content.get_rule("R-STATE-VERBS").reminder
    assert Attempts.day_score("W01-001", today()) == nil

    html = say(view, "She need to sleep.")
    assert text_of(html, "#result") =~ "Not quite"
    assert has_element?(view, "#you [data-marked]")
    refute html =~ "I need to sleep."

    html = say(view, "I need some sleep.")
    assert text_of(html, "#result") =~ "Correct"
    assert text_of(html, "#answer") == "I need to sleep."
    assert text_of(html, "#examples") =~ "Informal"
    assert Attempts.day_score("W01-001", today()) == 50
  end

  test "transformação: errada duas vezes, com o riscado, o treino e a nota 0", %{conn: conn} do
    view = open(conn)
    pass_cue(view)
    assert render(view) =~ "I work at home."

    html = say(view, "She work at home.")
    assert text_of(html, "#you [data-marked]") == "She work"
    assert html =~ Content.get_rule("R-PS-3S").reminder
    refute html =~ "She works at home."

    pt = view |> element("#pt-button") |> render_click() |> text_of("#pt-text")
    assert pt =~ Content.get_rule("R-PS-3S").rule_pt
    assert pt =~ "Não é bem isso"

    html = say(view, "She is working at home.")
    assert text_of(html, "#answer-diff [data-fix]") == "works"
    assert text_of(html, "#answer-diff") =~ "She"
    assert html =~ Content.get_rule("R-PS-3S").title
    assert text_of(html, "#side-feedback") =~ "Feedback"

    assert text_of(primary(view), "#answer") == "She works at home."
    html = say(view, "She works at home.")
    assert html =~ "What do you do?"
    assert Attempts.day_score("W01-026", today()) == 0
  end

  test "pergunta pessoal: a estrutura, depois o acerto, com a modelo e a ficha", %{conn: conn} do
    view = open(conn)
    pass_cue(view)
    pass_transform(view)
    assert render(view) =~ "What do you do?"

    html = say(view, "I teach English at a high school.")
    assert html =~ "Try this structure:"
    assert html =~ "I&#39;m a/an [job]."

    html = say(view, "I'm an English teacher.")
    assert text_of(html, "#result") =~ "Correct"
    assert text_of(html, "#answer") == "I'm a backend developer."
    assert text_of(html, "#you") == "I'm an English teacher."
    assert Attempts.day_score("W01-051", today()) == 100

    html = view |> element(~s(#answer a[phx-value-contraction="I'm"])) |> render_click()
    assert text_of(html, "#card-sheet") =~ Enum.at(Content.get_card("I'm").full, 0)
    assert Attempts.support_summary("W01-051", today()).card_opened == 1
    assert text_of(html, "#side-card") =~ "How it sounds"
    assert Attempts.support_summary("W01-051", today()).card_opened == 1
  end

  test "frase-ponte: as primeiras palavras, depois o acerto com as outras formas", %{conn: conn} do
    view = open(conn)
    pass_cue(view)
    pass_transform(view)
    pass_frame(view)
    assert render(view) =~ "Você precisa de alguns segundos para pensar na resposta."

    html = say(view, "Bananas are nice.")
    assert html =~ "Try starting with:"
    assert html =~ "Let me…"

    html = say(view, "Let me think.")
    assert text_of(html, "#result") =~ "Correct"
    assert text_of(html, "#answer") == "Let me think about that for a second."
    assert text_of(html, "#examples") =~ "Other ways to say it"
    refute text_of(html, "#examples") =~ "Let me think. "
    assert text_of(html, "#side-practiced") =~ "Also useful in this theme"
    assert Attempts.day_score("W01-076", today()) == 100
  end

  test "as duas transcrições divergem de verdade: pedido, depois marca interna", %{conn: conn} do
    view = open(conn)

    html = say(view, "I need to sleep. | She need to sleep.")
    assert text_of(html, "#result") =~ "Say it again"

    html = say(view, "She need to sleep.")
    assert text_of(html, "#result") =~ "Not quite"

    html = say(view, "I need to sleep. | Bananas are nice.")
    assert text_of(html, "#drill-toast") =~ "Saved for your next review."
    assert html =~ "I work at home."
    assert Attempts.day_score("W01-001", today()) == 0
  end

  test "a regra fixa ligada à P-CONTRACTIONS oferece a ficha, e só conta se abrir", %{conn: conn} do
    view = open(conn)
    html = say(view, "Yes, I'm.")

    assert text_of(html, "#opens-cards") =~ "Open the I'm card"
    refute has_element?(view, "#card-sheet")
    assert Attempts.support_summary("W01-001", today()).card_opened == 0

    view |> element(~s(#opens-cards a[phx-value-contraction="I'm"])) |> render_click()
    assert Attempts.support_summary("W01-001", today()).card_opened == 1
  end

  test "a sessão perdida: remontar a tela reabre na dica, sem gravar nada", %{conn: conn} do
    view = open(conn)
    pass_cue(view)
    say(view, "She work at home.")
    ref = Process.monitor(view.pid)
    Process.unlink(view.pid)
    GenServer.stop(view.pid, :normal)
    assert_receive {:DOWN, ^ref, _, _, _}, 1_000

    again = open(conn)
    html = render(again)
    assert text_of(html, "#you [data-marked]") == "She work"
    assert length(Map.keys(Attempts.day_scores(today()))) == 2

    assert text_of(say(again, "She works at home."), "#result") =~ "Correct"
    assert Attempts.day_score("W01-026", today()) == 50
  end

  test "o Judge fora do ar: o aviso antes de gravar, o erro próprio, e repetir funciona", %{
    conn: conn
  } do
    previous = Application.fetch_env!(:fluency_lab, HTTP)

    Application.put_env(
      :fluency_lab,
      HTTP,
      Keyword.put(previous, :base_url, "http://127.0.0.1:1")
    )

    on_exit(fn -> Application.put_env(:fluency_lab, HTTP, previous) end)

    {:ok, view, _html} = live(conn, ~p"/drill")
    assert text_of(render(view), "#judge-warning") =~ "The judge isn't responding"

    html = say(view, "I need to sleep.")
    assert text_of(html, "#drill-error") =~ "The judge isn't responding. Nothing was saved."
    assert Attempts.day_score("W01-001", today()) == nil
    assert Attempts.not_counted_by_item(today()) == %{}

    Application.put_env(:fluency_lab, HTTP, previous)
    assert text_of(say(view, "I need to sleep."), "#result") =~ "Correct"
  end
end
