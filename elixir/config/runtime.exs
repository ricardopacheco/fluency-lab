import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/fluency_lab start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :fluency_lab, FluencyLabWeb.Endpoint, server: true
end

config :fluency_lab, FluencyLabWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# O serviço de julgamento. O padrão é a porta que o docker-compose.yml publica nesta máquina.
config :fluency_lab, FluencyLab.Judge.HTTP,
  base_url: System.get_env("JUDGE_URL", "http://127.0.0.1:8001")

# O serviço de transcrição. O padrão é a porta do serviço roteirizado nesta máquina (docs/07, item 62).
config :fluency_lab, FluencyLab.Speech.HTTP,
  base_url: System.get_env("SPEECH_URL", "http://127.0.0.1:8002")

# A voz entra quando a transcrição está configurada: com SPEECH_URL, o drill grava; sem ele, fica o padrão
# do ambiente, a resposta digitada no desenvolvimento e nada na release (docs/07, item 62). No
# desenvolvimento, o banco também muda (config/dev.exs). Nos testes, SPEECH_URL só aponta o serviço
# roteirizado dos testes de :integration, e o Speech continua o de config/test.exs.
#
# Com a voz, entra também o S3 local das gravações, o VersityGW (docs/08, "A voz na tentativa"), e o
# endereço e as credenciais vêm só daqui, sem valor padrão: faltando uma das três variáveis, a subida falha,
# no desenvolvimento e na release.
if config_env() != :test and System.get_env("SPEECH_URL", "") != "" do
  config :fluency_lab, FluencyLab.Speech, impl: FluencyLab.Speech.HTTP
  config :fluency_lab, FluencyLab.Storage, impl: FluencyLab.Storage.S3

  s3 = [
    url: System.get_env("S3_URL", ""),
    access_key_id: System.get_env("S3_ACCESS_KEY_ID", ""),
    secret_access_key: System.get_env("S3_SECRET_ACCESS_KEY", "")
  ]

  if "" in Keyword.values(s3) do
    raise """
    environment variables S3_URL, S3_ACCESS_KEY_ID and S3_SECRET_ACCESS_KEY are required with SPEECH_URL:
    the recordings go to the local S3. See .env.example.
    """
  end

  config :fluency_lab, FluencyLab.Storage.S3, s3
end

# O pacote de conteúdo. O padrão é o do repositório, na máquina; no Docker, CONTENT_PACK aponta o volume.
config :fluency_lab, FluencyLab.Content,
  pack_path: System.get_env("CONTENT_PACK", Path.expand("../../tmp/packs/current", __DIR__))

# O fuso do dia de estudo. A data de cada tentativa sai dele (docs/07, item 61), e FluencyLab.Application
# recusa subir com um nome que não existe. Na release, a variável é obrigatória, para o dia nunca virar
# num fuso que ninguém escolheu.
timezone =
  if config_env() == :prod do
    System.get_env("APP_TIMEZONE") ||
      raise """
      environment variable APP_TIMEZONE is missing.
      For example: America/Sao_Paulo
      """
  else
    System.get_env("APP_TIMEZONE", "America/Sao_Paulo")
  end

config :fluency_lab, FluencyLab.Attempts.Clock, timezone: timezone

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :fluency_lab, FluencyLabWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/fluency_lab_web/router\.ex$"E,
        ~r"lib/fluency_lab_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_path =
    System.get_env("DATABASE_PATH") ||
      raise """
      environment variable DATABASE_PATH is missing.
      For example: /storage/db/fluency_lab.db
      """

  config :fluency_lab, FluencyLab.Repo,
    database: database_path,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "5")

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # PHX_HOST também decide de onde o LiveView aceita conexões. Por enquanto, HTTP puro:
  # o HTTPS local entra quando o app for testado nos aparelhos (docs/10).
  host = System.get_env("PHX_HOST") || "127.0.0.1"

  # Só na própria máquina, a menos que LISTEN_IP diga outra coisa. No Docker, o Dockerfile
  # abre dentro do contêiner, e o docker-compose.yml publica a porta só em 127.0.0.1.
  {:ok, listen_ip} =
    System.get_env("LISTEN_IP", "127.0.0.1") |> String.to_charlist() |> :inet.parse_address()

  config :fluency_lab, FluencyLabWeb.Endpoint,
    url: [host: host, port: String.to_integer(System.get_env("PORT", "4000")), scheme: "http"],
    http: [ip: listen_ip],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :fluency_lab, FluencyLabWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :fluency_lab, FluencyLabWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
