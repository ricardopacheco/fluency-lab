defmodule FluencyLab.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # A data de cada tentativa sai deste fuso: sem ele válido, é melhor nem subir.
    FluencyLab.Attempts.Clock.validate!()

    # A fala do usuário fica fora do relatório de crash de um LiveView (regra 1).
    Logger.add_translator({FluencyLabWeb.LogPrivacy, :translate})

    children = [
      FluencyLabWeb.Telemetry,
      FluencyLab.Repo,
      {Ecto.Migrator,
       repos: Application.fetch_env!(:fluency_lab, :ecto_repos), skip: skip_migrations?()},
      # Os envios da tela rodam aqui, fora do processo dela: uma aba fechada no meio não interrompe a
      # transação da tentativa e do áudio (docs/08, "A voz na tentativa").
      {Task.Supervisor, name: FluencyLab.TaskSupervisor},
      # Com a voz: o bucket das gravações e a sobra de uma queda, antes de a tela aceitar um envio.
      FluencyLab.Recordings.Startup,
      {Phoenix.PubSub, name: FluencyLab.PubSub},
      # Start a worker by calling: FluencyLab.Worker.start_link(arg)
      # {FluencyLab.Worker, arg},
      # Start to serve requests, typically the last entry
      FluencyLabWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: FluencyLab.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    FluencyLabWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp skip_migrations?() do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
