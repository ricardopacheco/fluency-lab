defmodule FluencyLab.Attempts.Clock do
  @moduledoc """
  A data local do estudo: o dia vira à meia-noite no fuso de `APP_TIMEZONE` (docs/07, item 61).

  A conversão usa o banco de fusos do `tzdata`, que vai dentro da release, com a atualização pela rede
  desligada. Por isso, o resultado não depende do `TZ` nem dos arquivos de fuso da máquina ou do
  contêiner. O porquê está em docs/08, "O fuso".
  """

  @database Tzdata.TimeZoneDatabase

  @doc "O nome do fuso em vigor."
  @spec timezone() :: String.t()
  def timezone, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:timezone]

  @doc "A data, no fuso, do instante `now`."
  @spec local_date(DateTime.t(), String.t()) :: Date.t()
  def local_date(%DateTime{} = now, timezone \\ timezone()) do
    now |> DateTime.shift_zone!(timezone, @database) |> DateTime.to_date()
  end

  @doc "Levanta um erro claro se o fuso não existir. A subida do app chama esta função primeiro."
  @spec validate!(term()) :: :ok
  def validate!(timezone \\ timezone()) do
    with true <- is_binary(timezone),
         {:ok, _} <- DateTime.shift_zone(DateTime.utc_now(), timezone, @database) do
      :ok
    else
      _ ->
        raise ArgumentError,
              "APP_TIMEZONE não é um fuso válido: #{inspect(timezone)}. " <>
                "Use um nome da base IANA, como America/Sao_Paulo."
    end
  end
end
