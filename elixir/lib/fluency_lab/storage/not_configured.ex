defmodule FluencyLab.Storage.NotConfigured do
  @moduledoc """
  O `FluencyLab.Storage` de uma instalação sem a voz (sem `SPEECH_URL`): toda chamada devolve
  `{:error, :not_configured}`, e nada sai.
  """

  @behaviour FluencyLab.Storage

  @impl true
  def put(_key, _body), do: {:error, :not_configured}

  @impl true
  def delete(_key), do: {:error, :not_configured}

  @impl true
  def list(_prefix, _continuation), do: {:error, :not_configured}

  @impl true
  def head_bucket, do: {:error, :not_configured}

  @impl true
  def create_bucket, do: {:error, :not_configured}
end
