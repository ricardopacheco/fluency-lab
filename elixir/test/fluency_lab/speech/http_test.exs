defmodule FluencyLab.Speech.HTTPTest do
  @moduledoc """
  O que o contrato não mostra em exemplo: a origem falsa, a regra das palavras, a resposta torta, a rede fora,
  sem retentativa, o tempo de espera e o `Audio`.
  """
  # A permissão da origem falsa é global.
  use ExUnit.Case, async: false

  alias FluencyLab.Audio
  alias FluencyLab.Speech.{HTTP, Status, Transcription}
  alias FluencyLab.SpeechContract

  @plug {Req.Test, __MODULE__}

  # A primeira resposta do contrato: 1,5 s de silêncio, com She works at home. / She work at home.
  @ok SpeechContract.examples() |> Enum.find(&(&1["status"] == 200)) |> Map.fetch!("response")
  @health SpeechContract.examples()
          |> Enum.find(&(&1["path"] == "/v1/health" and &1["status"] == 200))
          |> Map.fetch!("response")

  defp serve(status \\ 200, body) do
    Req.Test.stub(__MODULE__, fn conn ->
      conn |> Plug.Conn.put_status(status) |> Req.Test.json(body)
    end)
  end

  defp transcribe(audio \\ SpeechContract.audio!()) do
    HTTP.transcribe({:audio, audio}, plug: @plug)
  end

  defp word(word, start, stop), do: %{"word" => word, "start_ms" => start, "end_ms" => stop}

  describe "a origem falsa (docs/07, item 61)" do
    setup do
      previous = Application.fetch_env!(:fluency_lab, :allow_fake_speech)
      on_exit(fn -> Application.put_env(:fluency_lab, :allow_fake_speech, previous) end)
    end

    test "com a permissão, o serviço falso vale, como nos testes e no desenvolvimento" do
      serve(@ok)
      assert {:ok, %Transcription{origin: :fake}} = transcribe()

      serve(@health)
      assert {:ok, %Status{origin: :fake}} = HTTP.health(plug: @plug)
    end

    test "sem a permissão, como na release, a transcrição e a saúde do falso são recusadas" do
      Application.delete_env(:fluency_lab, :allow_fake_speech)

      serve(@ok)
      assert transcribe() == {:error, :fake_speech_refused}

      serve(@health)
      assert HTTP.health(plug: @plug) == {:error, :fake_speech_refused}
    end

    test "sem a permissão, a origem local vale" do
      Application.delete_env(:fluency_lab, :allow_fake_speech)

      serve(%{@ok | "origin" => "local"})
      assert {:ok, %Transcription{origin: :local}} = transcribe()

      serve(%{@health | "origin" => "local"})
      assert {:ok, %Status{origin: :local}} = HTTP.health(plug: @plug)
    end
  end

  describe "a regra das palavras" do
    test "a transcrição vazia é válida: é silêncio" do
      serve(%{@ok | "display" => %{@ok["display"] | "text" => "", "words" => []}})
      assert {:ok, %Transcription{display: %{text: "", words: []}}} = transcribe()
    end

    test "palavras coladas e com a mesma borda valem; a última pode acabar no fim do áudio" do
      body = %{
        @ok
        | "display" => %{
            @ok["display"]
            | "text" => "a b c",
              "words" => [word("a", 0, 0), word("b", 0, 700), word("c", 900, 1500)]
          }
      }

      serve(body)
      assert {:ok, %Transcription{display: %{words: [_, _, _]}}} = transcribe()
    end

    test "fora da regra é resposta fora do contrato" do
      cases = [
        {"sobreposta", [word("She", 0, 400), word("works", 370, 750)]},
        {"fora de ordem", [word("She", 370, 750), word("works", 0, 370)]},
        {"depois do fim do áudio", [word("She", 0, 370), word("works", 370, 1501)]},
        {"fim antes do começo", [word("She", 370, 0), word("works", 370, 750)]},
        {"tempo negativo", [word("She", -10, 370), word("works", 370, 750)]},
        {"tempo que não é inteiro", [word("She", 0, 370.5), word("works", 370.5, 750)]},
        {"palavra com espaço", [word("She works", 0, 750)]},
        {"palavra vazia", [word("", 0, 370), word("She", 370, 750)]},
        {"palavra sem tempo", [%{"word" => "She"}]}
      ]

      for {name, words} <- cases do
        text = words |> Enum.map(& &1["word"]) |> Enum.join(" ")
        serve(%{@ok | "display" => %{@ok["display"] | "text" => text, "words" => words}})

        assert transcribe() == {:error, :out_of_contract}, name
      end
    end

    test "o texto é sempre as palavras juntadas por um espaço" do
      for text <- ["She works at home", "She  works at home.", " She works at home."] do
        serve(%{@ok | "display" => %{@ok["display"] | "text" => text}})
        assert transcribe() == {:error, :out_of_contract}, text
      end
    end
  end

  describe "resposta fora do contrato" do
    test "a duração é a do áudio enviado: outra quer dizer outro arquivo" do
      serve(@ok)

      assert {:error, :out_of_contract} =
               transcribe(SpeechContract.audio!("sine-440hz-500ms.flac"))
    end

    test "valor novo vira erro, e nunca um átomo novo" do
      new = "valor_novo_#{System.unique_integer([:positive])}"

      for body <- [
            {200, %{@ok | "origin" => new}},
            {422, %{"error" => "invalid_audio", "reason" => new}},
            {422, %{"error" => "invalid_fake_transcript", "reason" => new}},
            {422, %{"error" => new}},
            {503, %{"error" => new}}
          ] do
        {status, json} = body
        serve(status, json)
        assert transcribe() == {:error, :out_of_contract}
      end

      serve(%{@health | "status" => new})
      assert HTTP.health(plug: @plug) == {:error, :out_of_contract}

      assert_raise ArgumentError, fn -> String.to_existing_atom(new) end
    end

    test "campo que falta ou no formato errado" do
      cases = [
        Map.delete(@ok, "proof"),
        Map.delete(@ok, "timing_ms"),
        %{@ok | "speech_code_sha256" => "curto"},
        %{@ok | "config_sha256" => String.duplicate("A", 64)},
        %{@ok | "audio" => %{"duration_ms" => 1500}},
        %{@ok | "audio" => %{@ok["audio"] | "samples_sha256" => "x"}},
        %{@ok | "timing_ms" => Map.delete(@ok["timing_ms"], "queue")},
        %{@ok | "timing_ms" => %{@ok["timing_ms"] | "total" => -1}},
        put_in(@ok, ["display", "model"], ""),
        put_in(@ok, ["proof", "time_step_ms"], 0),
        %{@ok | "display" => "She works at home."}
      ]

      for body <- cases do
        serve(body)
        assert transcribe() == {:error, :out_of_contract}
      end
    end

    test "campo novo é compatível: o cliente ignora o que não conhece" do
      serve(
        @ok
        |> Map.put("novo", 1)
        |> put_in(["timing_ms", "novo"], 1)
        |> put_in(["display", "novo"], 1)
      )

      assert {:ok, %Transcription{}} = transcribe()
    end

    test "um erro sem os campos dele" do
      for {status, body} <- [
            {413, %{"error" => "body_too_large"}},
            {415, %{"error" => "unsupported_media_type", "expected" => "audio/wav"}},
            {503, %{"error" => "unavailable"}},
            {503, %{"error" => "unavailable", "problems" => []}},
            {503, %{"error" => "unavailable", "problems" => [1]}},
            {422, %{"error" => "audio_too_long"}},
            {422, %{"error" => "invalid_audio"}},
            {500, %{"error" => "outro"}},
            {200, %{"error" => "transcription_failed"}}
          ] do
        serve(status, body)
        assert transcribe() == {:error, :out_of_contract}, inspect({status, body})
      end
    end

    test "corpo que não é JSON" do
      Req.Test.stub(__MODULE__, &Req.Test.text(&1, "Internal Server Error"))
      assert transcribe() == {:error, :out_of_contract}

      Req.Test.stub(__MODULE__, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, "{")
      end)

      assert transcribe() == {:error, :out_of_contract}
    end

    test "saúde torta" do
      for body <- [
            Map.delete(@health, "limits"),
            %{@health | "models" => nil},
            %{@health | "origin" => nil},
            Map.put(@health, "problems", ["p"]),
            %{@health | "limits" => %{"max_duration_ms" => 0, "body_max_bytes" => 1}},
            %{@health | "status" => "loading"}
          ] do
        serve(body)
        assert HTTP.health(plug: @plug) == {:error, :out_of_contract}
      end

      loading = %{
        @health
        | "status" => "loading",
          "origin" => nil,
          "config_sha256" => nil,
          "models" => nil
      }

      serve(503, Map.put(loading, "problems", ["p"]))
      assert HTTP.health(plug: @plug) == {:error, :out_of_contract}

      serve(503, %{loading | "status" => "unavailable"})
      assert HTTP.health(plug: @plug) == {:error, :out_of_contract}

      serve(200, loading)
      assert HTTP.health(plug: @plug) == {:error, :out_of_contract}
    end
  end

  describe "pedido que o cliente nem envia" do
    test "o texto digitado e o que não é áudio são recusados sem chamar o serviço" do
      Req.Test.stub(__MODULE__, fn _conn -> flunk("o serviço não devia ser chamado") end)

      assert HTTP.transcribe({:typed, "She works."}, plug: @plug) == {:error, :invalid_input}
      assert HTTP.transcribe({:audio, "fLaC"}, plug: @plug) == {:error, :invalid_input}

      assert HTTP.transcribe({:audio, %Audio{flac: nil, duration_ms: 0}}, plug: @plug) ==
               {:error, :invalid_input}

      assert HTTP.transcribe(nil, plug: @plug) == {:error, :invalid_input}
    end
  end

  describe "serviço fora" do
    test "a rede fora vira {:unavailable, motivo}" do
      Req.Test.stub(__MODULE__, &Req.Test.transport_error(&1, :econnrefused))

      assert transcribe() == {:error, {:unavailable, :econnrefused}}
      assert HTTP.health(plug: @plug) == {:error, {:unavailable, :econnrefused}}
    end

    test "sem retentativa: o 503 volta na hora, com um pedido só" do
      test_pid = self()

      Req.Test.stub(__MODULE__, fn conn ->
        send(test_pid, :called)
        conn |> Plug.Conn.put_status(503) |> Req.Test.json(%{"error" => "loading"})
      end)

      assert transcribe() == {:error, {:not_ready, :loading}}
      assert_received :called
      refute_received :called
    end

    test "o motor carregando ou sem carregar, na saúde, com os problems" do
      not_loaded = %{@health | "origin" => nil, "config_sha256" => nil, "models" => nil}

      serve(503, %{not_loaded | "status" => "loading"})

      assert {:error, {:not_ready, %Status{status: :loading, problems: []}}} =
               HTTP.health(plug: @plug)

      serve(503, Map.merge(not_loaded, %{"status" => "unavailable", "problems" => ["p"]}))

      assert {:error, {:not_ready, %Status{status: :unavailable, problems: ["p"]}}} =
               HTTP.health(plug: @plug)
    end
  end

  describe "o tempo de espera (estimativa, a medir no Dell)" do
    test "3 s mais metade da duração do áudio" do
      assert HTTP.transcribe_timeout(0) == 3_000
      assert HTTP.transcribe_timeout(7_000) == 6_500
      assert HTTP.transcribe_timeout(60_000) == 33_000
    end
  end

  describe "o Audio" do
    test "a duração sai do STREAMINFO, arredondada para baixo, como no serviço" do
      for {name, duration} <- [
            {"silence-1500ms.flac", 1_500},
            {"sine-440hz-500ms.flac", 500},
            {"silence-60000ms.flac", 60_000},
            {"silence-60001ms.flac", 60_001},
            {"silence-500ms-44100hz.flac", 500}
          ] do
        assert {:ok, %Audio{duration_ms: ^duration}} =
                 name |> SpeechContract.fixture() |> Audio.from_flac()
      end
    end

    test "sem o número de amostras, ou sem FLAC, não há duração" do
      assert Audio.from_flac(SpeechContract.fixture("silence-1500ms-no-length.flac")) ==
               {:error, :invalid_audio}

      assert Audio.from_flac("RIFF$WAVEfmt ") == {:error, :invalid_audio}
      assert Audio.from_flac("") == {:error, :invalid_audio}
    end

    test "o FLAC fica fora do inspect" do
      audio = SpeechContract.audio!()

      assert inspect(audio) == "#FluencyLab.Audio<duration_ms: 1500, ...>"
    end
  end
end
