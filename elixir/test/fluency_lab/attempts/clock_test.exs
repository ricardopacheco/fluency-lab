defmodule FluencyLab.Attempts.ClockTest do
  # Mexe na configuração e no ambiente do sistema, que são globais.
  use ExUnit.Case, async: false

  alias FluencyLab.Attempts.Clock

  @sao_paulo "America/Sao_Paulo"

  describe "local_date/2" do
    test "o dia vira à meia-noite local, e não à meia-noite em UTC" do
      assert Clock.local_date(~U[2026-11-02 23:59:59Z], @sao_paulo) == ~D[2026-11-02]
      assert Clock.local_date(~U[2026-11-03 00:00:00Z], @sao_paulo) == ~D[2026-11-02]
      assert Clock.local_date(~U[2026-11-03 02:59:59.999999Z], @sao_paulo) == ~D[2026-11-02]
      assert Clock.local_date(~U[2026-11-03 03:00:00Z], @sao_paulo) == ~D[2026-11-03]
    end

    test "o deslocamento vem da base, e não de um -3 fixo: em 2018 havia horário de verão" do
      assert Clock.local_date(~U[2018-12-02 01:59:59Z], @sao_paulo) == ~D[2018-12-01]
      assert Clock.local_date(~U[2018-12-02 02:00:00Z], @sao_paulo) == ~D[2018-12-02]
    end

    test "vale para outro fuso, inclusive adiante de UTC" do
      assert Clock.local_date(~U[2026-11-02 14:59:59Z], "Asia/Tokyo") == ~D[2026-11-02]
      assert Clock.local_date(~U[2026-11-02 15:00:00Z], "Asia/Tokyo") == ~D[2026-11-03]
      assert Clock.local_date(~U[2026-11-02 15:00:00Z], "Etc/UTC") == ~D[2026-11-02]
    end

    test "não depende do TZ da máquina" do
      previous = System.get_env("TZ")
      System.put_env("TZ", "Asia/Tokyo")

      on_exit(fn ->
        if previous, do: System.put_env("TZ", previous), else: System.delete_env("TZ")
      end)

      assert Clock.local_date(~U[2026-11-03 02:59:59Z], @sao_paulo) == ~D[2026-11-02]
    end
  end

  describe "validate!/1" do
    test "aceita um nome da base IANA" do
      assert Clock.validate!(@sao_paulo) == :ok
      assert Clock.validate!("Etc/UTC") == :ok
    end

    for bad <- ["", "America/Sao_Paul", "Mars/Olympus", "UTC-3", nil, 3] do
      test "recusa #{inspect(bad)}, dizendo o que fazer" do
        error = assert_raise ArgumentError, fn -> Clock.validate!(unquote(bad)) end

        assert Exception.message(error) =~ "APP_TIMEZONE"
        assert Exception.message(error) =~ inspect(unquote(bad))
      end
    end
  end

  describe "a subida do app" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, Clock)
      on_exit(fn -> Application.put_env(:fluency_lab, Clock, previous) end)
    end

    test "falha alto com um fuso inválido, antes de abrir qualquer coisa" do
      Application.put_env(:fluency_lab, Clock, timezone: "Mars/Olympus")

      assert_raise ArgumentError, ~r/APP_TIMEZONE/, fn ->
        FluencyLab.Application.start(:normal, [])
      end
    end

    test "o fuso em vigor é o da configuração" do
      Application.put_env(:fluency_lab, Clock, timezone: "Asia/Tokyo")

      assert Clock.timezone() == "Asia/Tokyo"
      assert Clock.local_date(~U[2026-11-02 15:00:00Z]) == ~D[2026-11-03]
    end
  end
end
