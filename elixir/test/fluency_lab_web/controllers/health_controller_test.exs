defmodule FluencyLabWeb.HealthControllerTest do
  use FluencyLabWeb.ConnCase, async: true

  test "GET /health responds 200", %{conn: conn} do
    conn = get(conn, ~p"/health")
    assert text_response(conn, 200) == "ok"
  end
end
