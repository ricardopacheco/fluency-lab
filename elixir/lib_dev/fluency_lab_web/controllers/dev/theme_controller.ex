defmodule FluencyLabWeb.Dev.ThemeController do
  @moduledoc """
  Página de conferência visual do tema. A rota só existe em desenvolvimento (`dev_routes`), e o módulo fica
  em `lib_dev/`, fora do que a release compila.
  """
  use FluencyLabWeb, :controller

  def show(conn, _params), do: render(conn, :show, page_title: "Theme check")
end
