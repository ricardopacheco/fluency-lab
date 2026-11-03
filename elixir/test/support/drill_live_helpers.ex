defmodule FluencyLabWeb.DrillLiveHelpers do
  @moduledoc """
  O que os testes da tela do drill fazem com ela: abrir, responder pelo formulário, tocar no botão principal
  e ler o texto de um trecho do HTML.
  """

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  use FluencyLabWeb, :verified_routes

  @endpoint FluencyLabWeb.Endpoint

  @doc "Abre `/drill` e devolve a view."
  def open(conn) do
    {:ok, view, _html} = live(conn, ~p"/drill")
    view
  end

  @doc "Responde pelo formulário, como o *Send*."
  def say(view, text) do
    view |> form("form[phx-submit=submit]", %{answer: text}) |> render_submit()
  end

  @doc "Toca no botão principal da tela de feedback."
  def primary(view), do: view |> element("#primary-action") |> render_click()

  @doc """
  O texto de `selector` no HTML, com os espaços colapsados. Os espaços sozinhos entre duas tags somem no
  parser do LiveViewTest; o espaço de verdade é conferido em `drill_components_test.exs`, com o HTML que o
  componente gera.
  """
  def text_of(html, selector) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end
end
