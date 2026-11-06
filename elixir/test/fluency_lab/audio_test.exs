defmodule FluencyLab.AudioTest do
  @moduledoc """
  A conferência do cabeçalho do FLAC, com as fixtures do contrato da transcrição, todas sintéticas, e os
  limites, presos ao contrato.
  """
  use ExUnit.Case, async: true

  alias FluencyLab.Audio
  alias FluencyLab.SpeechContract

  # Onde fica o MD5 das amostras: "fLaC" (4), o cabeçalho do bloco (4) e 18 bytes do STREAMINFO antes dele.
  @md5_at 26

  defp from_fixture(name), do: name |> SpeechContract.fixture() |> Audio.from_flac()

  describe "o que passa" do
    test "16 kHz, mono e 16 bits, com a duração do STREAMINFO arredondada para baixo, como no serviço" do
      for {name, duration} <- [
            {"silence-1500ms.flac", 1_500},
            {"sine-440hz-500ms.flac", 500},
            {"silence-60000ms.flac", 60_000}
          ] do
        assert {:ok, %Audio{duration_ms: ^duration}} = from_fixture(name), name
      end
    end

    test "o hash é o dos bytes, em hexadecimal minúsculo, como a tentativa o grava" do
      flac = SpeechContract.fixture("silence-1500ms.flac")
      assert {:ok, %Audio{flac: ^flac, sha256: sha256}} = Audio.from_flac(flac)
      assert sha256 == :sha256 |> :crypto.hash(flac) |> Base.encode16(case: :lower)
    end

    test "um MD5 que não confere passa: quem decodifica e confere é o serviço" do
      assert {:ok, %Audio{}} = from_fixture("silence-1500ms-bad-md5.flac")
      assert {:ok, %Audio{}} = from_fixture("silence-1500ms-truncated.flac")
    end
  end

  describe "o que é recusado antes de qualquer pedido" do
    test "o formato que o serviço também recusaria, com o motivo do contrato" do
      for {name, reason} <- [
            {"silence-500ms-44100hz.flac", :sample_rate},
            {"silence-500ms-stereo.flac", :channels},
            {"silence-500ms-24bit.flac", :bits_per_sample},
            {"silence-1500ms-no-length.flac", :unknown_length},
            {"silence-60001ms.flac", :too_long}
          ] do
        assert from_fixture(name) == {:error, {:invalid_audio, reason}}, name
      end
    end

    test "o MD5 zerado, porque o serviço só confere um MD5 que existe" do
      flac = SpeechContract.fixture("silence-1500ms.flac")
      <<head::binary-size(@md5_at), _md5::binary-size(16), rest::binary>> = flac

      assert Audio.from_flac(head <> <<0::128>> <> rest) ==
               {:error, {:invalid_audio, :md5_missing}}
    end

    test "o que não é FLAC, ou não começa pelo STREAMINFO" do
      assert Audio.from_flac("RIFF$WAVEfmt ") == {:error, {:invalid_audio, :not_flac}}
      assert Audio.from_flac("") == {:error, {:invalid_audio, :not_flac}}

      <<"fLaC", _header::binary-size(4), rest::binary>> =
        SpeechContract.fixture("silence-1500ms.flac")

      # Um bloco PADDING (1) no lugar do STREAMINFO.
      assert Audio.from_flac("fLaC" <> <<1, 0, 0, 34>> <> rest) ==
               {:error, {:invalid_audio, :not_flac}}
    end

    test "acima do teto de bytes, sem ler o resto" do
      flac = SpeechContract.fixture("silence-1500ms.flac")
      padding = Audio.max_flac_bytes() - byte_size(flac)

      assert {:ok, %Audio{}} = Audio.from_flac(flac <> :binary.copy(<<0>>, padding))

      assert Audio.from_flac(flac <> :binary.copy(<<0>>, padding + 1)) ==
               {:error, {:invalid_audio, :too_large}}
    end
  end

  describe "os limites" do
    test "ficam aqui e são os do contrato da transcrição" do
      limits = SpeechContract.load()["limits"]

      assert Audio.max_duration_ms() == 60_000
      assert Audio.max_duration_ms() == limits["max_duration_ms"]
      assert Audio.max_flac_bytes() == limits["body_max_bytes"]
      assert Audio.max_flac_bytes() == Audio.max_duration_ms() * 34 + 65_536
    end
  end

  test "o FLAC fica fora do inspect" do
    assert inspect(SpeechContract.audio!()) == "#FluencyLab.Audio<duration_ms: 1500, ...>"
  end
end
