defmodule FluencyLab.Repo do
  use Ecto.Repo,
    otp_app: :fluency_lab,
    adapter: Ecto.Adapters.SQLite3
end
