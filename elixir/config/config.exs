# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :fluency_lab,
  ecto_repos: [FluencyLab.Repo],
  generators: [timestamp_type: :utc_datetime]

config :fluency_lab, FluencyLab.Judge, impl: FluencyLab.Judge.HTTP

# Sem SPEECH_URL, a release não tem transcrição, e o drill não julga. Com ela, entra o Speech.HTTP
# (config/runtime.exs). O falso só entra em dev.exs e test.exs.
config :fluency_lab, FluencyLab.Speech, impl: FluencyLab.Speech.NotConfigured

# O S3 local das gravações só entra com a voz, e o endereço e as credenciais só vêm do config/runtime.exs
# (docs/08, "A voz na tentativa"). Sem ele, nada sai.
config :fluency_lab, FluencyLab.Storage, impl: FluencyLab.Storage.NotConfigured

# Em toda escrita, o commit só volta depois de chegar ao disco: o histórico de aprendizagem não se
# perde numa queda de energia (decisão do usuário, 2026-11-02; docs/07, item 61). O padrão do
# ecto_sqlite3 é :normal, que no WAL pode perder os últimos commits.
config :fluency_lab, FluencyLab.Repo,
  synchronous: :full,
  # Com isto, a linha que um INSERT OR REPLACE apagaria passa pelo gatilho de DELETE, que recusa. É um
  # reforço: a migração *_protect_history.exs já recusa o REPLACE em cada tabela protegida.
  custom_pragmas: [recursive_triggers: true]

# O banco de fusos vai dentro da release, e nada o atualiza pela rede (docs/08, "O fuso").
config :tzdata, :autoupdate, :disabled

# Configure the endpoint
config :fluency_lab, FluencyLabWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: FluencyLabWeb.ErrorHTML, json: FluencyLabWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: FluencyLab.PubSub,
  live_view: [signing_salt: "DjtroVra"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
# O .wasm da libflac.js (assets/vendor/libflacjs) sai ao lado do app.js, com hash no nome, e o import dele vira
# o endereço /assets/js/...: o gravador o passa à biblioteca (assets/js/recorder.js).
config :esbuild,
  version: "0.25.4",
  fluency_lab: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=. --loader:.wasm=file --public-path=/assets/js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.3",
  fluency_lab: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# O campo da resposta é a fala do usuário em texto (regra 1): fica fora dos logs de parâmetros do Phoenix e do
# LiveView, em todo nível, e da última mensagem de um crash. O resto do crash fica em FluencyLabWeb.LogPrivacy.
config :phoenix, :filter_parameters, ["password", "answer"]

# A interface é em inglês, e o português só aparece no botão PT (docs/03, "Idioma e sotaque").
config :fluency_lab, FluencyLabWeb.Gettext, default_locale: "en"

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
