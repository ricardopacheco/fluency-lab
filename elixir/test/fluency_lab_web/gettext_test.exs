defmodule FluencyLabWeb.GettextTest do
  @moduledoc "As mensagens fixas em português são conteúdo que o usuário lê: nenhuma pode ficar sem tradução."
  use ExUnit.Case, async: true

  @pt Path.expand("../../priv/gettext/pt/LC_MESSAGES/default.po", __DIR__)
  @pot Path.expand("../../priv/gettext/default.pot", __DIR__)

  defp messages(path) do
    ~r/msgid "((?:[^"\\]|\\.)+)"\n(?:msgid_plural "(?:[^"\\]|\\.)+"\n)?((?:msgstr(?:\[\d\])? "(?:[^"\\]|\\.)*"\n?)+)/
    |> Regex.scan(File.read!(path), capture: :all_but_first)
  end

  test "toda mensagem de default.pot tem tradução em pt" do
    translated = messages(@pt)

    assert length(translated) == length(messages(@pot))

    for [msgid, msgstr] <- translated do
      refute msgstr =~ ~r/msgstr(\[\d\])? ""/, "sem tradução: #{msgid}"
    end
  end

  test "as variáveis de cada mensagem continuam na tradução" do
    for [msgid, msgstr] <- messages(@pt) do
      for [variable] <- Regex.scan(~r/%\{\w+\}/, msgid) do
        assert msgstr =~ variable, "#{msgid} perdeu #{variable}"
      end
    end
  end

  test "a interface é em inglês, e o português só vem pedindo" do
    assert Gettext.get_locale(FluencyLabWeb.Gettext) == "en"

    assert Gettext.dgettext(FluencyLabWeb.Gettext, "default", "Not quite") == "Not quite"

    assert Gettext.with_locale(FluencyLabWeb.Gettext, "pt", fn ->
             Gettext.dgettext(FluencyLabWeb.Gettext, "default", "Not quite")
           end) == "Não é bem isso"
  end
end
