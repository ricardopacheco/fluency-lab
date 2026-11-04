defmodule FluencyLab.Speech.ContractTest do
  @moduledoc """
  Cada exemplo de `data/contracts/speech/v1.json` passa pelo cliente real, com um plug servindo a resposta do
  contrato. Um caso, um campo ou um valor novo no contrato faz este teste falhar.
  """
  use ExUnit.Case, async: true

  alias FluencyLab.Speech.{HTTP, Status, Transcript, Transcription, Word}
  alias FluencyLab.SpeechContract

  @plug {Req.Test, __MODULE__}

  for example <- SpeechContract.examples() do
    test "exemplo: #{example["name"]}" do
      example = unquote(Macro.escape(example))
      test_pid = self()

      Req.Test.stub(__MODULE__, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn, length: 4_000_000)

        send(test_pid, {
          :request,
          conn.method,
          conn.request_path,
          Plug.Conn.get_req_header(conn, "content-type"),
          Plug.Conn.get_req_header(conn, "x-fake-transcript"),
          body
        })

        conn
        |> Plug.Conn.put_status(example["status"])
        |> Req.Test.json(example["response"])
      end)

      result = SpeechContract.call(example, plug: @plug)

      assert SpeechContract.mask(result) == SpeechContract.expected(example)

      assert_received {:request, method, path, content_type, fake_header, body}
      assert {method, path} == {example["method"], example["path"]}

      if example["path"] == "/v1/transcribe" do
        # O FLAC cru, sem multipart nem base64, e nenhum outro campo: nem o item, nem a resposta.
        assert body == SpeechContract.body(example)
        assert content_type == ["audio/flac"]
        assert fake_header == List.wrap(SpeechContract.fake_header(example))
      else
        assert body == ""
      end
    end
  end

  describe "o que o cliente conhece do contrato" do
    setup do
      %{contract: SpeechContract.load()}
    end

    test "é a versão 1, com as chaves de sempre", %{contract: contract} do
      assert contract["contract"] == "speech"
      assert contract["version"] == 1

      assert contract |> Map.keys() |> Enum.sort() ==
               ~w(audio contract description examples fake_transcript fields fixtures limits order states values version volatile words)
    end

    test "o formato do áudio é o que o app grava (docs/05)", %{contract: contract} do
      assert contract["audio"]["content_type"] == "audio/flac"

      assert Map.take(contract["audio"], ~w(sample_rate channels bits_per_sample)) == %{
               "sample_rate" => 16_000,
               "channels" => 1,
               "bits_per_sample" => 16
             }
    end

    test "os estados e os grupos de campos", %{contract: contract} do
      assert contract["states"] |> Map.keys() |> Enum.sort() ==
               ~w(failing loading ready unavailable)

      assert contract["fields"] |> Map.keys() |> Enum.sort() ==
               ~w(audio error health request transcribed transcription word)
    end

    test "os campos de cada corpo são os dos structs", %{contract: contract} do
      fields = contract["fields"]

      assert sorted_keys(fields["transcribed"]) == struct_keys(Transcription)
      assert sorted_keys(fields["transcription"]) == struct_keys(Transcript)
      assert sorted_keys(fields["word"]) == struct_keys(Word)
      assert sorted_keys(fields["health"]) == struct_keys(Status)

      {:ok, transcription} = HTTP.transcribe({:audio, SpeechContract.audio!()}, plug: serve_ok())
      assert sorted_keys(fields["audio"]) == sorted_keys(transcription.audio)

      assert sorted_keys(fields["error"]) ==
               ~w(body_max_bytes duration_ms error expected found max_duration_ms problems reason)

      assert sorted_keys(fields["request"]) ==
               ~w(body content_type fake_transcript fake_transcript_header)
    end

    test "os formatos voláteis são os que o cliente confere", %{contract: contract} do
      volatile = contract["volatile"]

      assert volatile["speech_code_sha256"] == "^[0-9a-f]{64}$"
      assert volatile["config_sha256"] == "^[0-9a-f]{64}$"
    end

    test "o cabeçalho do serviço roteirizado é o que os testes montam", %{contract: contract} do
      fake = contract["fake_transcript"]
      json = Jason.decode!(fake["example"]["json"])

      assert fake["header"] == "X-Fake-Transcript"

      assert SpeechContract.fake_header(json["display"], json["proof"]) ==
               fake["example"]["header_value"]
    end

    test "toda origem vira o átomo certo", %{contract: contract} do
      for origin <- contract["values"]["origin"] do
        assert {:ok, %Transcription{origin: atom}} =
                 HTTP.transcribe({:audio, SpeechContract.audio!()},
                   plug: serve_ok(%{"origin" => origin})
                 )

        assert Atom.to_string(atom) == origin
      end
    end

    test "as chaves de timing_ms são as que o cliente lê", %{contract: contract} do
      {:ok, transcription} = HTTP.transcribe({:audio, SpeechContract.audio!()}, plug: serve_ok())

      assert sorted_keys(transcription.timing_ms) == Enum.sort(contract["values"]["timing_ms"])
    end

    test "todo motivo de invalid_audio e de invalid_fake_transcript vira o átomo certo", %{
      contract: contract
    } do
      for {error, values} <- [
            {"invalid_audio", contract["values"]["invalid_audio"]},
            {"invalid_fake_transcript", contract["values"]["invalid_fake_transcript"]}
          ],
          reason <- values do
        plug = serve(422, %{"error" => error, "reason" => reason})

        assert {:error, {tag, atom}} =
                 HTTP.transcribe({:audio, SpeechContract.audio!()}, plug: plug)

        assert {Atom.to_string(tag), Atom.to_string(atom)} == {error, reason}
      end
    end

    test "todo erro e todo estado têm um exemplo, que o cliente conhece", %{contract: contract} do
      examples = SpeechContract.examples()
      errors = for %{"response" => %{"error" => error}} <- examples, uniq: true, do: error
      statuses = for %{"response" => %{"status" => status}} <- examples, uniq: true, do: status
      states = for %{"state" => state} <- examples, uniq: true, do: state

      assert Enum.sort(errors) == Enum.sort(contract["values"]["error"])
      assert Enum.sort(statuses) == Enum.sort(contract["values"]["status"])
      assert Enum.sort(states) == contract["states"] |> Map.keys() |> Enum.sort()
    end
  end

  defp serve(status, body) do
    fn conn -> conn |> Plug.Conn.put_status(status) |> Req.Test.json(body) end
  end

  # A primeira resposta do contrato, com 1,5 s de silêncio, e o que se quiser trocar nela.
  defp serve_ok(fields \\ %{}) do
    example = Enum.find(SpeechContract.examples(), &(&1["status"] == 200))
    serve(200, Map.merge(example["response"], fields))
  end

  defp sorted_keys(map), do: map |> Map.keys() |> Enum.map(&to_string/1) |> Enum.sort()

  defp struct_keys(module) do
    module.__struct__()
    |> Map.from_struct()
    |> Map.keys()
    |> Enum.map(&to_string/1)
    |> Enum.sort()
  end
end
