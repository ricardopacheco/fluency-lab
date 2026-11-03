defmodule FluencyLabWeb.Dev.ThemeHTMLTest do
  use FluencyLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

  alias FluencyLabWeb.Dev.ThemeHTML

  @tokens_json Path.expand("../../../../../prototyping/design-system/tokens.json", __DIR__)

  test "a rota não existe fora de desenvolvimento", %{conn: conn} do
    assert conn |> get("/dev/theme") |> response(404)
  end

  test "mostra todos os tokens, marcada como dado de exemplo" do
    html = rendered_to_string(ThemeHTML.show(%{}))
    tokens = @tokens_json |> File.read!() |> Jason.decode!()

    names =
      for %{"name" => name} <-
            tokens["color"]["tokens"] ++
              tokens["spacing"]["tokens"] ++
              tokens["radius"]["tokens"] ++
              tokens["size"]["tokens"] ++
              tokens["breakpoint"]["tokens"] ++
              Enum.flat_map(tokens["type"]["groups"], & &1["styles"]) do
        name
      end

    assert html =~ "Example data"
    assert Enum.reject(names, &(html =~ &1)) == []
  end
end
