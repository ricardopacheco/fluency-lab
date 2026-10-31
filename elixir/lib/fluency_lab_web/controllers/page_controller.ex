defmodule FluencyLabWeb.PageController do
  use FluencyLabWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
