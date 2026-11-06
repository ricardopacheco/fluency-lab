# Imagens do app e do Judge. O local casa com estas versões pelo mise.toml.
# Cada serviço é um alvo deste arquivo; o docker-compose.yml escolhe o alvo.
ARG ELIXIR_IMAGE=hexpm/elixir:1.20.5-erlang-29.1.2-debian-trixie-20261027-slim
ARG RUNTIME_IMAGE=debian:trixie-20261027-slim
ARG PYTHON_IMAGE=python:3.14.10-slim-trixie
ARG UV_IMAGE=ghcr.io/astral-sh/uv:0.13.6

# Judge: o serviço de julgamento. O uv fica só na construção; a imagem roda o .venv direto.
FROM ${UV_IMAGE} AS uv-bin

FROM ${PYTHON_IMAGE} AS judge-build

COPY --from=uv-bin /uv /usr/local/bin/uv

# Compila o .venv aqui: a imagem final não grava bytecode, e o serviço sobe sem compilar as dependências.
ENV UV_PYTHON_DOWNLOADS=never UV_NO_CACHE=1 UV_COMPILE_BYTECODE=1

WORKDIR /srv/python
COPY python/pyproject.toml python/uv.lock ./
RUN uv sync --frozen --no-dev --extra judge

FROM ${PYTHON_IMAGE} AS judge

RUN useradd --no-create-home --uid 1000 judge

WORKDIR /srv/python
COPY --from=judge-build /srv/python/.venv .venv
COPY python/fluency fluency

USER judge

# O pacote vem do volume, de fora da imagem, e nenhum código lê data/ (docs/07, item 61).
ENV PYTHONPATH=/srv/python \
    PYTHONDONTWRITEBYTECODE=1 \
    JUDGE_PACK=/packs/current

EXPOSE 8000

# Dá 503 sem pacote válido, e o urlopen falha com isso. Sem curl, para a imagem não ganhar um pacote só para isto.
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD ["/srv/python/.venv/bin/python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/v1/health', timeout=3)"]

# 0.0.0.0 abre a porta dentro do contêiner; quem a limita a 127.0.0.1 é o docker-compose.yml.
CMD ["/srv/python/.venv/bin/uvicorn", "fluency.services.judge:app", "--host", "0.0.0.0", "--port", "8000"]

# App: fica por último, para continuar sendo o alvo padrão de um docker build sem --target.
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

# APP_UID é o dono de ./storage na máquina, para o usuário do contêiner poder gravar no banco, em ./storage/db.
ARG APP_UID=1000

# O curl serve ao healthcheck do docker-compose.yml.
RUN apt-get update -y \
    && apt-get install -y --no-install-recommends curl libncurses6 libsctp1 libstdc++6 openssl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid "${APP_UID}" app \
    && mkdir -p /app /storage/db \
    && chown app:app /app /storage/db

WORKDIR /app
COPY --from=app-build --chown=app:app /build/_build/prod/rel/fluency_lab ./

USER app

# LISTEN_IP abre a porta dentro do contêiner; quem a limita a 127.0.0.1 é o docker-compose.yml.
# O pacote vem do volume, como no Judge (JUDGE_PACK).
ENV LANG=C.UTF-8 \
    PHX_SERVER=true \
    PORT=4000 \
    LISTEN_IP=0.0.0.0 \
    DATABASE_PATH=/storage/db/fluency_lab.db \
    CONTENT_PACK=/packs/current

EXPOSE 4000

CMD ["bin/fluency_lab", "start"]
