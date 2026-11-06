defmodule FluencyLab.StorageTest do
  @moduledoc "A fachada do S3 local: o nome do bucket, que sai do banco, e a implementação da configuração."
  # A configuração do Storage é global.
  use ExUnit.Case, async: false

  import Mox

  alias FluencyLab.Storage

  doctest FluencyLab.Storage

  setup :verify_on_exit!

  test "o bucket sai do nome do banco, sem a extensão e com _ trocado por -" do
    assert Storage.bucket("/repo/storage/fluency_lab_dev_voice.db") == "fluency-lab-dev-voice"
    assert Storage.bucket("/x/sem_extensao") == "sem-extensao"
    assert Storage.bucket() == "fluency-lab-test"
  end

  test "a configuração troca o nome, como nos testes de :integration" do
    previous = Application.fetch_env!(:fluency_lab, Storage)
    on_exit(fn -> Application.put_env(:fluency_lab, Storage, previous) end)

    Application.put_env(
      :fluency_lab,
      Storage,
      Keyword.put(previous, :bucket, "fluency-lab-test-7")
    )

    assert Storage.bucket() == "fluency-lab-test-7"
  end

  test "um nome que o S3 não aceita" do
    for name <- ["fluency-lab", "abc", "a.b-c", String.duplicate("a", 63)] do
      assert Storage.valid_bucket?(name), name
    end

    for name <- [
          "ab",
          String.duplicate("a", 64),
          "Fluency-lab",
          "fluency_lab",
          "-fluency",
          "fluency-",
          "a..b",
          "192.168.0.1",
          "com espaço",
          "a/b",
          "fluency-lab\n"
        ] do
      refute Storage.valid_bucket?(name), name
    end
  end

  test "cada chamada vai à implementação da configuração" do
    expect(Storage.Mock, :put, fn "k", "corpo" -> :ok end)
    expect(Storage.Mock, :delete, fn "k" -> :ok end)
    expect(Storage.Mock, :list, fn "attempts/", "c" -> {:ok, %{keys: [], next: nil}} end)
    expect(Storage.Mock, :head_bucket, fn -> {:error, {:status, 404}} end)
    expect(Storage.Mock, :create_bucket, fn -> :ok end)

    assert Storage.put("k", "corpo") == :ok
    assert Storage.delete("k") == :ok
    assert Storage.list("attempts/", "c") == {:ok, %{keys: [], next: nil}}
    assert Storage.head_bucket() == {:error, {:status, 404}}
    assert Storage.create_bucket() == :ok
  end

  test "sem a voz, nada sai: o NotConfigured recusa tudo" do
    for result <- [
          Storage.NotConfigured.put("k", "corpo"),
          Storage.NotConfigured.delete("k"),
          Storage.NotConfigured.list("attempts/", nil),
          Storage.NotConfigured.head_bucket(),
          Storage.NotConfigured.create_bucket()
        ] do
      assert result == {:error, :not_configured}
    end
  end
end
