import Config

# O banco de teste é descartável: fica em tmp/ e de propósito não lê DATABASE_PATH,
# para um teste nunca alcançar o banco de verdade.
config :fluency_lab, FluencyLab.Repo,
  database: Path.expand("../../tmp/elixir-test/fluency_lab_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

config :fluency_lab, FluencyLab.Judge, impl: FluencyLab.Judge.Mock

config :fluency_lab, allow_fake_speech: true
config :fluency_lab, FluencyLab.Speech, impl: FluencyLab.Speech.Fake

# O S3 nos testes de unidade é o Mox. Os de :integration trocam pelo cliente, contra o VersityGW de testes,
# na porta 8004, com os dados em tmp/elixir-test/s3 e estas credenciais, que só existem nele (docs/08,
# "Testes"). De propósito, não lê S3_URL nem as credenciais: um teste nunca alcança o S3 de verdade.
config :fluency_lab, FluencyLab.Storage, impl: FluencyLab.Storage.Mock

config :fluency_lab, FluencyLab.Storage.S3,
  url: "http://127.0.0.1:8004",
  access_key_id: "fluency-lab-test",
  secret_access_key: "fluency-lab-test-secret"

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :fluency_lab, FluencyLabWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "OYWzlVQbVGlbv/5ljuS8SqEHKkao+9r1w3LFugrctMqdwnwOZNm9juCjgYhBGv7c",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
