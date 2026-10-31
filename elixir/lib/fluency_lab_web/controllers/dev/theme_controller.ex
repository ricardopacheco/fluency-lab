defmodule FluencyLabWeb.Dev.ThemeController do
  @moduledoc """
  Página de conferência visual do tema. A rota só existe em desenvolvimento (`dev_routes`).
  """
  use FluencyLabWeb, :controller

  def show(conn, _params), do: render(conn, :show, page_title: "Theme check")
end
