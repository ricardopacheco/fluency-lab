# Fluency Lab

Web app local para praticar **fala em inglês** à exaustão, com correção na hora e métricas de todas as tentativas. A meta é uma fala entre C1 e C2 na CEFR, com foco em entrevistas e conversas ([01](docs/01-perfil-e-objetivos.md)).

## Overview

**Status:** Fase 0. O app já tem o drill dos 4 tipos de ponta a ponta, ainda sem voz (`v0.8.0`). Estão prontos e revisados o [conjunto de referência v0.2](data/golden-set/README.md), a lição 1 e as fichas de contrações. A próxima entrega é a voz no drill. O estado em detalhe fica em [10](docs/10-andamento.md).

### Regras absolutas

1. **Voz só local.** Nenhum app, IA ou teste processa a sua voz fora da rede de casa. Nenhuma IA externa (o Claude, os agentes dele ou outro serviço) ouve os seus áudios. Ela pode ler as transcrições e ouvir o áudio do conteúdo e o gerado pela IA local.
2. **Nada pago.** Só software livre ou gratuito e conteúdo grátis.
3. **Conteúdo 100% correto.** Nada entra nos drills sem revisão. Só a IA local, na conversa, pode errar; para isso existem a revisão diária e a auditoria semanal.

Conversar com pessoas fica fora do escopo: o foco é o treino exaustivo com IA.

### Como funciona

| Onde | Papel |
|---|---|
| **Dell (produção)** | Roda o app (Phoenix LiveView e SQLite) e os serviços Python de IA e de julgamento, no Docker. Os dados privados ficam em `storage/`. |
| **PC e celular** | Usam o app do Dell pelo Google Chrome, pela rede de casa, com HTTPS próprio. |
| **Desenvolvimento** | No PC, sem IA. O que precisa de IA roda no Dell, onde também há um Claude Code para o trabalho em par. |

A arquitetura está em [05](docs/05-arquitetura.md), e a construção, em [08](docs/08-construcao-do-app.md).

### Organização do repositório

```
fluency-lab/
├── docs/            decisões, requisitos, arquitetura e andamento
├── data/            tudo commitado: o material, o conjunto de referência, os catálogos e o
│                    manifesto dos downloads, o CMUdict e os contratos dos serviços
├── python/          o pacote fluency: julgamento, serviços HTTP, conteúdo e pipeline de downloads
├── elixir/          o app Phoenix
├── prototyping/     os esboços, os fluxos e o design system aprovados
├── storage/         dados privados, fora do git: banco, gravações, áudio gerado e backups
├── tmp/             descartável, fora do git: downloads, pacotes de conteúdo e logs
├── .claude/agents/  agentes especializados: Elixir/Erlang, Python e banco de dados
├── CLAUDE.md        acordo de trabalho com o Claude e regras do projeto
├── Dockerfile e docker-compose.yml   os serviços, um alvo por serviço
├── .env.example     modelo do .env, que guarda os segredos fora do git
└── bin/mise-local e mise.toml        versões fixas do uv, do Erlang e do Elixir, instaladas em tmp/
```

Os formatos dos dados estão no [`data/README.md`](data/README.md), e o uso do app, no [`elixir/README.md`](elixir/README.md).

### Documentos

| Doc | Conteúdo |
|---|---|
| [01 – Perfil e objetivos](docs/01-perfil-e-objetivos.md) | Quem, para quê, onde trava, restrições, dispositivos |
| [02 – Plano de estudos](docs/02-plano-de-estudos.md) | Rotina diária e semanal, alvos, medição |
| [03 – Requisitos do app](docs/03-requisitos-do-app.md) | Módulos, correção, ouvinte exigente, estatísticas, conteúdo |
| [04 – Revisão e confiança](docs/04-revisao-e-confianca.md) | Modelo em 4 camadas, revisão diária, auditoria semanal, o que sai da rede |
| [05 – Arquitetura](docs/05-arquitetura.md) | Hardware, serviços, latência, dados e backup, riscos |
| [06 – Fontes de conteúdo](docs/06-fontes-de-conteudo.md) | Listas, frases, áudios, licenças |
| [07 – Pontos em aberto](docs/07-pontos-em-aberto.md) | Decisões e o que ainda falta decidir |
| [08 – Construção do app](docs/08-construcao-do-app.md) | Stack, estrutura, frontend, backend e testes |
| [09 – Revisão crítica](docs/09-revisao-critica-2026-10-24.md) | Revisão independente das premissas (2026-10-24), guardada na íntegra |
| [10 – Andamento](docs/10-andamento.md) | Onde paramos e o próximo passo (comece por aqui ao retomar) |
| [Conjunto de referência](data/golden-set/README.md) | 313 frases com gabarito para medir corretor e transcrição |

A base são três pesquisas de outubro de 2026: métodos de estudo com evidência, viabilidade da voz local no hardware disponível e fontes de conteúdo gratuitas. As referências estão em cada documento.

### Roadmap

| Fase | Entrega |
|---|---|
| 0 | Plano de estudos rodando sem o app. Dell preparado (driver, Docker, HTTPS local). Conjunto de referência. Benchmark de transcrição com gravações suas. Cópia local do VOA Learning English. |
| 1 (MVP) | Drills dos 4 tipos (PT → EN, transformação, pergunta pessoal e frase-ponte), com respostas pré-validadas, correção na hora, estatísticas por tentativa e ciclo de revisão diária (pacote da revisão e retorno aplicado), backup e restauração. Sem LLM, que entra com a conversa. O escopo está em [07](docs/07-pontos-em-aberto.md), item 49. |
| 2 | Shadowing com nota por som, áudio real nos drills, onde houver, e o dicionário de palavras e *phrasal verbs*. |
| 3 | Monólogo 4/3/2, pasta de entrada (Syncthing) e lembretes no app (WebSocket). |
| 4 | Conversa (entrevista, roleplay, livre) com IA local e relatório no fim. |
| 5 | Ditado, HVPT e playlists sem as mãos. |

## Setup

Todos os comandos rodam da raiz do repositório.

### Produção (Dell)

**Precisa de:** git, Docker e Python 3.14. O app e os serviços são construídos no Docker; o Python só gera o pacote de conteúdo, com a biblioteca padrão.

1. **Clonar:**
   ```bash
   git clone <repositório privado> fluency-lab
   cd fluency-lab
   ```
2. **Criar o `.env`:**
   ```bash
   cp .env.example .env
   openssl rand -base64 64 | tr -d '\n'   # cole o resultado em SECRET_KEY_BASE
   ```
   Confira o `APP_TIMEZONE` e, no Docker rootless, o `APP_USER`, como o arquivo explica.
3. **Gerar o pacote de conteúdo** em `tmp/packs/`. Ele é recusado se a árvore do git não estiver limpa, se algo não estiver revisado ou se o julgamento mudou sem atualizar o retrato.
   ```bash
   PYTHONPATH=python python3 -B -m fluency.content.make_pack
   ```
4. **Subir e carregar o pacote no banco:**
   ```bash
   docker compose up --build -d
   docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"
   ```
5. **Conferir:**
   ```bash
   curl http://127.0.0.1:8001/v1/health   # o Judge, com a versão do pacote
   curl http://127.0.0.1:4000/health      # o app
   ```

**Por enquanto:**
- as portas ficam só em `127.0.0.1`, e o acesso pelo PC e pelo celular vem com o HTTPS, na entrega da voz;
- sem a transcrição, o drill no Docker mostra um aviso e não julga.

**Atualizar:**
```bash
git pull
PYTHONPATH=python python3 -B -m fluency.content.make_pack   # se o conteúdo ou o julgamento mudaram
docker compose up --build -d
docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"
```
A carga avisa se o Judge estiver noutro pacote, e nada é julgado até os dois baterem. Para o Judge ler um pacote novo sem reiniciar, use `curl -X POST http://127.0.0.1:8001/v1/reload`.

### Desenvolvimento

**Precisa de:**

| Ferramenta | Versão | Para quê |
|---|---|---|
| git | recente | Versionar |
| mise | recente, em qualquer pasta do `PATH` | Instala as versões fixas do `mise.toml` em `tmp/mise`, por `bin/mise-local` |
| Python | 3.14, do sistema (`/usr/bin` ou `/usr/local/bin`) | Scripts de conteúdo e dados, só com a biblioteca padrão. O uv usa este Python. |
| uv, Erlang e Elixir | 0.13.6, 29.1.2 e 1.20.5-otp-29, fixos no `mise.toml` | Testes e serviços Python; o app na máquina |
| Docker | recente | Os serviços em contêiner |
| Disco | 1,5 GB (downloads básicos); uns 30 GB com tudo | `tmp/downloads/` |

1. **Instalar as ferramentas:**
   ```bash
   bin/mise-local install
   export PYTHONPATH=python
   ```
2. **Conferir os dados commitados** (sem download):
   ```bash
   python3 -B -m fluency.golden_set.validate
   python3 -B -m fluency.judge.frames
   python3 -B -m fluency.content.eval_frames --battery data/content/packs/week-01/frame-battery-blind-2.jsonl
   ```
3. **Baixar os dados básicos** (1,5 GB), necessários para montar a lição e validar as fichas:
   ```bash
   python3 -m fluency.pipeline.fetch --tier 1
   ```
   As outras tiers e os podcasts estão em [06](docs/06-fontes-de-conteudo.md) e no [`data/README.md`](data/README.md).
4. **Montar e validar o material.** Os arquivos gerados devem sair idênticos aos commitados, com o `git status` limpo.
   ```bash
   python3 -B -m fluency.content.build_week01
   python3 -B -m fluency.content.validate_rules
   python3 -B -m fluency.content.validate_contractions
   python3 -B -m fluency.content.eval_linters            # com --scan 3000000, uns 4 min
   ```
5. **Gerar o pacote, subir o Judge e o app:**
   ```bash
   bin/mise-local exec -- sh -c 'PYTHONPATH=python python3 -B -m fluency.content.make_pack'
   bin/mise-local exec -- sh -c 'cd python && uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 8001'
   # em outro terminal:
   bin/mise-local exec -- sh -c 'cd elixir && mix setup && mix content.load && mix phx.server'
   ```
   - **O drill** fica em `http://127.0.0.1:4000/drill`. Na máquina, a resposta é digitada, e o teste no navegador está no [README do app](elixir/README.md#a-tela-do-drill).
   - **O banco** fica em `storage/fluency_lab_dev.db`, ou onde `DATABASE_PATH` mandar.
   - **O dia de estudo** vira à meia-noite em `APP_TIMEZONE`, e o padrão é `America/Sao_Paulo`.
   - **Os limites do pedido ao Judge** mudam com `JUDGE_ANSWER_MAX_CHARS`, `JUDGE_WORD_MAX_CHARS` e `JUDGE_ITEM_ID_MAX_CHARS` ([`data/README.md`](data/README.md)).
6. **Rodar os testes:**
   ```bash
   bin/mise-local exec -- sh -c 'cd python && uv run --extra judge --extra speech pytest'
   bin/mise-local exec -- sh -c 'cd elixir && mix test'                       # sem nada externo
   bin/mise-local exec -- sh -c 'cd elixir && mix test --include integration' # com os dois serviços de pé
   ```
   - **O `:integration` precisa** do Judge na 8001 e do serviço de transcrição com o motor roteirizado na 8002:
     ```bash
     bin/mise-local exec -- sh -c 'cd python && SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 8002'
     ```
   - **A recarga do Judge** só é testada se o pacote `current` for o que ele já carregou.

Depois de mudar o código do julgamento, são quatro passos: commit, pacote novo, `docker compose up --build` e a carga.
