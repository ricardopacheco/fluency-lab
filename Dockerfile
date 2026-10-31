# Imagem do app. O local casa com estas versões pelo mise.toml.
# Cada serviço é um alvo deste arquivo; o docker-compose.yml escolhe o alvo.
ARG ELIXIR_IMAGE=hexpm/elixir:1.20.5-erlang-29.1.2-debian-trixie-20261027-slim
ARG RUNTIME_IMAGE=debian:trixie-20261027-slim

FROM ${ELIXIR_IMAGE} AS app-build

RUN apt-get update -y \
    && apt-get install -y --no-install-recommends build-essential ca-certificates git \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force

COPY elixir/mix.exs elixir/mix.lock ./
RUN mix deps.get --only prod

# A configuração de execução só entra depois de compilar, porque ela pede os segredos.
COPY elixir/config/config.exs elixir/config/prod.exs config/
RUN mix deps.compile && mix assets.setup

COPY elixir/priv priv
COPY elixir/lib lib
COPY elixir/assets assets
RUN mix compile && mix assets.deploy

COPY elixir/config/runtime.exs config/
RUN mix release

FROM ${RUNTIME_IMAGE} AS app

# APP_UID é o dono de ./storage na máquina, para o usuário do contêiner poder gravar lá.
ARG APP_UID=1000

# O curl serve ao healthcheck do docker-compose.yml.
RUN apt-get update -y \
    && apt-get install -y --no-install-recommends curl libncurses6 libstdc++6 openssl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid "${APP_UID}" app \
    && mkdir /app /storage \
    && chown app:app /app /storage

WORKDIR /app
COPY --from=app-build --chown=app:app /build/_build/prod/rel/fluency_lab ./

USER app

# LISTEN_IP abre a porta dentro do contêiner; quem a limita a 127.0.0.1 é o docker-compose.yml.
ENV LANG=C.UTF-8 \
    PHX_SERVER=true \
    PORT=4000 \
    LISTEN_IP=0.0.0.0 \
    DATABASE_PATH=/storage/fluency_lab.db

EXPOSE 4000

CMD ["bin/fluency_lab", "start"]
