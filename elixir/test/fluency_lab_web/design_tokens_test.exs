defmodule FluencyLabWeb.DesignTokensTest do
  @moduledoc """
  Confere o tema do app com a fonte da verdade, `prototyping/design-system/tokens.json`.
  Um token novo ou um valor mudado ali faz este teste falhar até o `assets/css/app.css` acompanhar.
  """
  use ExUnit.Case, async: true

  @design_system Path.expand("../../../prototyping/design-system", __DIR__)
  @app_css Path.expand("../../assets/css/app.css", __DIR__)
  @app_fonts Path.expand("../../priv/static/fonts", __DIR__)

  setup_all do
    tokens = @design_system |> Path.join("tokens.json") |> File.read!() |> Jason.decode!()
    css = @app_css |> File.read!() |> strip_comments()

    %{tokens: tokens, css: css, themes: themes(css), theme_vars: theme_vars(css)}
  end

  test "tokens.json não traz família de tokens que este teste não conheça", %{tokens: tokens} do
    assert tokens |> Map.keys() |> Enum.sort() ==
             ~w(breakpoint color daisy name radius size spacing type version)
  end

  describe "as pendências da fonte e do foco (docs/10, fatia 8)" do
    test "nada pede um peso que a Fira Sans do projeto não tem" do
      files = Path.wildcard(Path.expand("../../lib/fluency_lab_web/**/*.{ex,heex}", __DIR__))

      assert files != []

      for file <- files, do: refute(File.read!(file) =~ ~r/font-(bold|extrabold|black)\b/, file)
    end

    test "<label class=\"input\"> tem um contorno só: o do rótulo, e o campo de dentro fica sem",
         %{
           css: css
         } do
      assert css =~
               ~r/label\.input:focus-within\s*\{\s*outline: 2px solid var\(--color-primary\) !important/

      assert css =~ ~r/label\.input input:focus-visible\s*\{\s*outline: none !important/
    end
  end

  describe "temas do daisyUI" do
    test "claro e escuro batem exatamente com os tokens", %{tokens: tokens, themes: themes} do
      assert themes["light"] == expected_theme(tokens, "light", "true", "false")
      assert themes["dark"] == expected_theme(tokens, "dark", "false", "true")
    end
  end

  describe "tokens fora do daisyUI, em @theme" do
    test "apelidos de resultado", %{tokens: tokens, theme_vars: vars} do
      expected =
        for %{"name" => name, "value" => "{" <> rest} <- tokens["color"]["tokens"], into: %{} do
          {"--color-#{name}", "var(--#{String.trim_trailing(rest, "}")})"}
        end

      assert map_size(expected) == 5
      assert Map.take(vars, Map.keys(expected)) == expected
    end

    test "color-base-muted é só registrado, sem valor próprio", %{css: css} do
      assert css =~ ~r/@theme reference \{\s*--color-base-muted: currentColor;\s*\}/
    end

    test "escala de espaço", %{tokens: tokens, theme_vars: vars} do
      expected =
        for %{"name" => name, "value" => value} <- tokens["spacing"]["tokens"], into: %{} do
          {"--spacing-#{name}", value}
        end

      assert Map.take(vars, Map.keys(expected)) == expected
    end

    test "estilos de texto", %{tokens: tokens, theme_vars: vars} do
      expected =
        for %{"styles" => styles} <- tokens["type"]["groups"], style <- styles, reduce: %{} do
          acc ->
            Map.merge(acc, %{
              "--text-#{style["name"]}" => style["fontSize"],
              "--text-#{style["name"]}--line-height" => style["lineHeight"],
              "--text-#{style["name"]}--font-weight" => to_string(style["fontWeight"])
            })
        end

      assert Map.take(vars, Map.keys(expected)) == expected
    end

    test "tamanhos e larguras", %{tokens: tokens, theme_vars: vars} do
      expected =
        for %{"name" => name, "value" => value} <- tokens["size"]["tokens"], into: %{} do
          case name do
            "size-" <> rest -> {"--spacing-#{rest}", value}
            "width-" <> rest -> {"--container-#{rest}", value}
          end
        end

      assert Map.take(vars, Map.keys(expected)) == expected
    end

    test "os breakpoints são o md e o lg padrão do Tailwind", %{tokens: tokens, css: css} do
      values = Map.new(tokens["breakpoint"]["tokens"], &{&1["name"], &1["value"]})

      assert values == %{"bp-tablet" => "768px", "bp-desktop" => "1024px"}
      refute css =~ "--breakpoint-"
    end
  end

  describe "fonte" do
    test "a pilha do token é a fonte padrão", %{tokens: tokens, theme_vars: vars} do
      assert vars["--font-sans"] == tokens["type"]["families"]["sans"]
    end

    test "@font-face de cada peso, servido pelo próprio app", %{tokens: tokens, css: css} do
      expected =
        for %{"family" => family, "file" => file, "weight" => weight} <- tokens["type"]["fonts"] do
          %{
            "font-family" => ~s("#{family}"),
            "src" => ~s[url("/#{file}") format("truetype")],
            "font-weight" => weight,
            "font-style" => "normal",
            "font-display" => "swap"
          }
        end

      assert font_faces(css) == expected
      refute css =~ ~r{https?://}
    end

    test "os arquivos em priv/static/fonts são idênticos aos do Design System", %{tokens: tokens} do
      files =
        ["OFL.txt" | Enum.map(tokens["type"]["fonts"], &Path.basename(&1["file"]))]

      for file <- files do
        source = sha256(Path.join([@design_system, "fonts", file]))
        copy = sha256(Path.join(@app_fonts, file))

        assert copy == source, "#{file} difere da cópia em prototyping/design-system/fonts"
      end
    end
  end

  # Regras do README do DS, em "Tipografia" e "Forma e profundidade".
  describe "regras globais" do
    test "sem itálico, nem sintético", %{css: css} do
      assert css =~ "font-synthesis-style: none;"
      assert css =~ "font-style: normal !important;"
    end

    test "foco de 2px em color-primary, afastado 2px", %{css: css} do
      assert css =~ "outline: 2px solid var(--color-primary) !important;"
      assert css =~ "outline-offset: 2px !important;"
    end

    test "sem sombra", %{css: css} do
      assert css =~ "--shadow-*: initial;"
      assert css =~ "--drop-shadow-*: initial;"
    end
  end

  defp expected_theme(tokens, id, default, prefersdark) do
    colors =
      for %{"name" => name, "value" => %{^id => value}} <- tokens["color"]["tokens"], into: %{} do
        {"--#{name}", value}
      end

    others =
      for %{"name" => name, "value" => value} <-
            tokens["radius"]["tokens"] ++ tokens["daisy"]["tokens"],
          into: %{} do
        {"--#{name}", value}
      end

    colors
    |> Map.merge(others)
    |> Map.merge(%{
      "name" => ~s("#{id}"),
      "default" => default,
      "prefersdark" => prefersdark,
      "color-scheme" => ~s("#{id}")
    })
  end

  defp strip_comments(css), do: Regex.replace(~r{/\*.*?\*/}s, css, "")

  defp themes(css) do
    ~r/@plugin "daisyui\/packages\/bundle\/daisyui-theme" \{(.*?)\n\}/s
    |> Regex.scan(css, capture: :all_but_first)
    |> Map.new(fn [block] ->
      declarations = declarations(block)
      {String.trim(declarations["name"], ~s(")), declarations}
    end)
  end

  defp theme_vars(css) do
    ~r/@theme[^{]*\{(.*?)\n\}/s
    |> Regex.scan(css, capture: :all_but_first)
    |> Enum.reduce(%{}, fn [block], acc -> Map.merge(acc, declarations(block)) end)
  end

  defp font_faces(css) do
    ~r/@font-face \{(.*?)\n\}/s
    |> Regex.scan(css, capture: :all_but_first)
    |> Enum.map(fn [block] -> declarations(block) end)
  end

  defp declarations(block) do
    ~r/^\s*([\w-]+):\s*(.+?);\s*$/m
    |> Regex.scan(block, capture: :all_but_first)
    |> Map.new(fn [name, value] -> {name, value} end)
  end

  defp sha256(path), do: :crypto.hash(:sha256, File.read!(path))
end
