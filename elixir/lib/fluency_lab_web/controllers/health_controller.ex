defmodule FluencyLabWeb.HealthController do
  use FluencyLabWeb, :controller

  def show(conn, _params), do: text(conn, "ok")
end
