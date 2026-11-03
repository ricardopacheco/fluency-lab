defmodule FluencyLab.SettingsTest do
  use FluencyLab.DataCase, async: false

  alias FluencyLab.Settings
  alias FluencyLab.Settings.{Values, Version}

  describe "a primeira versão" do
    test "existe depois das migrações, uma só" do
      assert Repo.aggregate(Version, :count) == 1
    end

    test "traz os números registrados em docs/" do
      assert %Version{id: id, values: %Values{} = values} = Settings.current()
      assert is_integer(id)

      # docs/03, "Pontuação de cada tentativa e intervalos"; docs/07, itens 21 e 59.
      assert values.points_correct == 100
      assert values.points_self_corrected == 50
      assert values.points_wrong == 0
      # docs/03, "Ouvinte exigente": até 3 vezes (configurável); docs/07, item 49.
      assert values.repeat_requests == 3
      # docs/03, "Fluxo de correção": o padrão é 2, por estimativa do Claude.
      assert values.chunk_hint_words == 2
    end

    test "passa pela mesma validação de uma atualização" do
      assert Values.changeset(Settings.current().values, %{}).valid?
    end

    test "tem a data de quando foi gravada" do
      assert %DateTime{} = Settings.current().inserted_at
    end
  end

  describe "update/1" do
    test "cria uma versão nova e não altera a antiga" do
      old = Settings.current()

      assert {:ok, %Version{} = new} = Settings.update(%{chunk_hint_words: 3})

      assert new.id > old.id
      assert new.values.chunk_hint_words == 3
      assert new.values.points_correct == 100
      assert Settings.current().id == new.id
      assert Settings.get_version(old.id) == old
      assert Settings.get_version(old.id).values.chunk_hint_words == 2
    end

    test "o histórico fica completo, da mais nova para a mais antiga" do
      old = Settings.current()
      {:ok, second} = Settings.update(%{repeat_requests: 2})
      {:ok, third} = Settings.update(%{repeat_requests: 4})

      assert Enum.map(Settings.list_versions(), & &1.id) == [third.id, second.id, old.id]
    end

    test "sem mudança real, não cria versão" do
      old = Settings.current()

      assert {:ok, same} = Settings.update(%{repeat_requests: old.values.repeat_requests})
      assert same.id == old.id
      assert Repo.aggregate(Version, :count) == 1
    end

    test "aceita as chaves em string, como vêm de um formulário" do
      assert {:ok, new} = Settings.update(%{"repeat_requests" => "5"})
      assert new.values.repeat_requests == 5
    end

    test "uma versão gravada volta do banco igual" do
      {:ok, new} = Settings.update(%{points_self_corrected: 60})
      assert Settings.get_version(new.id).values == new.values
    end

    for {field, value} <- [
          points_correct: 101,
          points_correct: -1,
          points_self_corrected: 101,
          points_wrong: -1,
          repeat_requests: -1,
          repeat_requests: 11,
          chunk_hint_words: 0,
          chunk_hint_words: 11
        ] do
      test "recusa #{field} = #{value}, fora da faixa" do
        assert_refused(%{unquote(field) => unquote(value)}, unquote(field))
      end
    end

    for {field, value} <- [
          points_correct: "muito",
          repeat_requests: 2.5,
          repeat_requests: [3],
          chunk_hint_words: true,
          chunk_hint_words: nil
        ] do
      test "recusa #{field} = #{inspect(value)}, com o tipo errado" do
        assert_refused(%{unquote(field) => unquote(value)}, unquote(field))
      end
    end

    test "recusa uma pontuação que premia o erro" do
      assert_refused(%{points_wrong: 80}, :points_self_corrected)
      assert_refused(%{points_self_corrected: 100, points_correct: 90}, :points_self_corrected)
    end

    test "recusa um valor desconhecido, que sumiria em silêncio" do
      assert {:error, changeset} = Settings.update(%{chunk_hint_word: 3})
      assert "valor desconhecido: chunk_hint_word" in errors_on(changeset).values
      assert Repo.aggregate(Version, :count) == 1
    end

    defp assert_refused(attrs, field) do
      before = Settings.current()

      assert {:error, changeset} = Settings.update(attrs)
      assert Map.has_key?(errors_on(changeset), field)
      assert Settings.current() == before
      assert Repo.aggregate(Version, :count) == 1
    end
  end

  describe "o banco" do
    test "recusa reescrever ou apagar uma versão" do
      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!(~s(UPDATE settings_versions SET "values" = '{}'))
      end

      assert_raise Exqlite.Error, ~r/proibido/, fn ->
        Repo.query!("DELETE FROM settings_versions")
      end
    end
  end
end
