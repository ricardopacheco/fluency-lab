# Fluency Lab

Plano de estudos e web app local para praticar **fala em inglês** à exaustão, com correção na hora e métricas de evolução de todas as tentativas.

**Objetivo:** chegar a uma fala entre C1 e C2 na CEFR, com foco em entrevistas e conversas. O app roda na rede de casa, sem login e sem nada pago, e a voz nunca sai de lá ([01](docs/01-perfil-e-objetivos.md)).

> **Status:** Fase 0. As decisões antes de construir o app estão fechadas (`v0.4.0`). O [conjunto de referência v0.2](data/golden-set/README.md), a lição 1 e as fichas de contrações estão prontos e revisados. O app está em construção e já tem o drill dos 4 tipos de ponta a ponta, ainda sem voz: a resposta é digitada, só na máquina de desenvolvimento. O estado em detalhe fica em [10](docs/10-andamento.md).

## Regras absolutas

1. **Voz só local, por privacidade total.** Nenhum app, IA ou teste deste projeto processa a sua voz fora da rede de casa. Nenhuma IA externa (o Claude, os agentes dele ou qualquer outro serviço) ouve os seus áudios, sob hipótese nenhuma; ela pode ler as suas transcrições e ouvir o áudio gerado pela IA local e o do conteúdo. Conversar ao vivo com pessoas fica fora do escopo (você pratica isso por outros meios); o foco aqui é o treino exaustivo com IA.
2. **Nada pago.** Só software livre ou gratuito e conteúdo grátis.
3. **Conteúdo 100% correto.** O material escrito ou selecionado pelo Claude não pode ter erro, e nada entra nos drills sem estar revisado. Só a IA local, na conversa, pode errar; para isso existem a revisão diária e a auditoria semanal.

## Como o projeto está organizado

```
fluency-lab/
├── README.md        este arquivo
├── CLAUDE.md        acordo de trabalho com o Claude, regras e memória do projeto
├── .claude/agents/  agentes especializados: Elixir/Erlang, Python e banco de dados
├── docs/            documentação do projeto: decisões, requisitos, arquitetura e andamento
├── data/            arquivos de dados, todos commitados: o material, o conjunto de referência,
│                    os catálogos e o manifesto dos downloads, o CMUdict e os contratos
├── python/          todo o código Python, no pacote fluency (julgamento, serviços HTTP, conteúdo,
│                    conjunto de referência, pipeline de downloads e lembretes)
├── elixir/          o app Phoenix
├── storage/         dados privados, fora do git: banco, gravações, áudio gerado e backups
├── tmp/             descartável, fora do git: downloads (baixados de novo pelo manifesto), logs,
│                    pacotes de conteúdo e o banco de teste
├── Dockerfile       as imagens dos serviços, cada um num alvo
├── docker-compose.yml  sobe os serviços, com a porta só em 127.0.0.1
├── .env.example     modelo do .env, que guarda os segredos fora do git
├── bin/mise-local   roda o mise com tudo dentro de tmp/mise, sem tocar na pasta do usuário
└── mise.toml        fixa as versões do uv, do Erlang e do Elixir e guarda o cache do uv em tmp/
```

- **`prototyping/`:** os esboços, os fluxos e o design system aprovados, copiados dos Artifacts.
- **Ainda vai nascer:** `devops/` (scripts de setup, se forem precisos).
- **Formatos dos dados:** [`data/README.md`](data/README.md). **Organização interna de `python/`:** [`python/fluency/paths.py`](python/fluency/paths.py) reúne todos os caminhos.
- A decisão sobre a estrutura está em [08](docs/08-construcao-do-app.md#estrutura-do-repositório).

## Setup: do clone até rodar

### Dependências

| Ferramenta | Versão | Para quê |
|---|---|---|
| git | recente | Clonar e versionar |
| mise | recente, em qualquer pasta do `PATH` | Instala o uv, o Erlang e o Elixir dentro do projeto, por `bin/mise-local` |
| Python | 3.14, do sistema (`/usr/bin` ou `/usr/local/bin`, fora da pasta pessoal) | Os scripts de dados, conteúdo e conjunto de referência. Só a biblioteca padrão: não há nada para instalar. O uv usa este Python e não baixa outro. |
| uv | 0.13.6, fixa no `mise.toml` | Os testes e os serviços. O núcleo não tem dependências; os serviços declaram as suas em extras de `python/pyproject.toml`, e as versões ficam em `python/uv.lock`. |
| Espaço em disco | 1,5 GB para os downloads básicos (tier 1); uns 30 GB com tudo | Os downloads, em `tmp/downloads/` |
| Erlang e Elixir | 29.1.2 e 1.20.5-otp-29, fixas no `mise.toml` | O app, na máquina |
| Docker | recente | O app e os serviços em contêiner |

### Passo a passo

Todos os comandos rodam da raiz do repositório.

1. **Clonar** (o repositório remoto ainda não existe):
   ```bash
   git clone <endereço do repositório> fluency-lab
   cd fluency-lab
   bin/mise-local install   # instala o uv, o Erlang e o Elixir em tmp/mise
   export PYTHONPATH=python
   ```
2. **Conferir os dados commitados** (não precisa de download):
   ```bash
   python3 -B -m fluency.golden_set.validate   # conjunto de referência
   python3 -B -m fluency.judge.frames          # testes internos dos moldes
   python3 -B -m fluency.content.eval_frames --battery data/content/packs/week-01/frame-battery-blind-2.jsonl
   ```
3. **Baixar os dados básicos** (tier 1, 1,5 GB). São necessários para montar a lição e validar as fichas:
   ```bash
   python3 -m fluency.pipeline.fetch --tier 1
   ```
   Opcional: as outras tiers (`--tier 2 3 4`) e os podcasts marcados nas listas de `data/pipeline/catalog/` (`python3 -m fluency.pipeline.catalog fetch`). O detalhe está em [06](docs/06-fontes-de-conteudo.md) e no [`data/README.md`](data/README.md).
4. **Montar e validar o material:**
   ```bash
   python3 -B -m fluency.content.build_week01            # monta a lição 1
   python3 -B -m fluency.content.validate_rules          # biblioteca de regras
   python3 -B -m fluency.content.validate_contractions   # fichas de contrações
   python3 -B -m fluency.content.eval_linters            # regras fixas (com --scan 3000000, uns 4 min)
   ```
   Os arquivos gerados (`items.jsonl` e os `REVIEW.md`) devem sair idênticos aos commitados: `git status` limpo.
5. **Rodar os testes** (não precisa de download):
   ```bash
   bin/mise-local exec -- sh -c 'cd python && uv run --extra judge pytest'
   ```
6. **Gerar o pacote de conteúdo**, a partir de uma árvore limpa, com tudo em `reviewed`:
   ```bash
   bin/mise-local exec -- sh -c 'PYTHONPATH=python python3 -B -m fluency.content.make_pack'   # grava em tmp/packs/; o formato está em data/README.md
   ```
   Pelo `bin/mise-local`, o git não lê a configuração da sua pasta pessoal. O pacote é recusado se a árvore não estiver limpa, se algo não estiver em `reviewed`, se o julgamento mudou sem atualizar o retrato ou se houver um campo que a carga do app recusaria.
7. **Rodar o app na máquina:** o banco fica em `storage/fluency_lab_dev.db`, ou onde `DATABASE_PATH` mandar. O dia de estudo vira à meia-noite no fuso de `APP_TIMEZONE`; o padrão é `America/Sao_Paulo`.
   ```bash
   bin/mise-local exec -- sh -c 'cd elixir && mix setup && mix phx.server'   # o drill em http://127.0.0.1:4000/drill
   bin/mise-local exec -- sh -c 'cd elixir && mix test'
   ```
   O drill precisa do pacote carregado (abaixo) e do serviço de julgamento (passo 8). Na máquina, a resposta é digitada; o passo a passo do teste no navegador está no [README do app](elixir/README.md#a-tela-do-drill).
   **Carregar o pacote no banco** do passo 6. A carga é sempre um comando, e nada carrega sozinho ao subir. Carregar de novo o mesmo pacote não muda nada, e um pacote alterado ou com material fora de `reviewed` é recusado:
   ```bash
   bin/mise-local exec -- sh -c 'cd elixir && mix content.load'   # lê CONTENT_PACK ou tmp/packs/current
   ```
8. **Rodar o serviço de julgamento na máquina:** ele lê `tmp/packs/current` (ou a pasta do `JUDGE_PACK`) e só recebe texto. O contrato está em [`data/contracts/judge/v1.json`](data/contracts/judge/v1.json).
   ```bash
   bin/mise-local exec -- sh -c 'cd python && uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 8001'
   curl http://127.0.0.1:8001/v1/health
   ```
   O app o procura em `JUDGE_URL`; o padrão é esse endereço. Com ele de pé, `mix test --include integration` confere o contrato contra o serviço real. A recarga só é testada se o pacote `current` for o mesmo que o Judge já carregou, para o teste não trocar o pacote dele.
   Os limites do pedido (resposta, palavra e ID) mudam com `JUDGE_ANSWER_MAX_CHARS`, `JUDGE_WORD_MAX_CHARS` e `JUDGE_ITEM_ID_MAX_CHARS`. Sem elas, valem os padrões do [`data/README.md`](data/README.md).
9. **Rodar no Docker:** as portas ficam só em `127.0.0.1`: o app na 4000, com o volume `./storage` e `./tmp/packs` sem escrita, e o Judge na 8001, só com `./tmp/packs`, sem escrita. O Judge precisa do pacote do passo 6: sem pacote válido, ou com um pacote gerado de outro código do julgamento, ele fica de pé em 503, dizendo o motivo, e o app sobe assim mesmo.
   ```bash
   cp .env.example .env   # preencha o SECRET_KEY_BASE, confira o APP_TIMEZONE e, no Docker rootless, o APP_USER, como o arquivo explica
   docker compose up --build
   docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"   # carrega o pacote no banco
   curl -X POST http://127.0.0.1:8001/v1/reload   # depois de gerar outro pacote, sem reiniciar
   ```
   Depois de gerar outro pacote, são os dois comandos. A carga avisa se o Judge estiver noutro pacote, com outra versão ou outro conteúdo, e, enquanto os pacotes forem diferentes, nada é julgado.
   Depois de mudar o código do julgamento, são quatro passos: commit, pacote novo, `docker compose up --build` e a carga. Este passo ainda vai trazer os outros serviços Python, o HTTPS local e a restauração do backup ([07](docs/07-pontos-em-aberto.md), item 2).

## Documentos

| Doc | Conteúdo |
|---|---|
| [01 – Perfil e objetivos](docs/01-perfil-e-objetivos.md) | Quem, para quê, onde trava, restrições, dispositivos |
| [02 – Plano de estudos](docs/02-plano-de-estudos.md) | Rotina diária e semanal, alvos, o que fazer antes do app, medição |
| [03 – Requisitos do app](docs/03-requisitos-do-app.md) | Módulos, correção, ouvinte exigente, estatísticas, conteúdo |
| [04 – Revisão e confiança](docs/04-revisao-e-confianca.md) | Modelo em 4 camadas, revisão diária, auditoria semanal, o que sai da rede |
| [05 – Arquitetura](docs/05-arquitetura.md) | Hardware, serviços, latência, dados e backup, riscos |
| [06 – Fontes de conteúdo](docs/06-fontes-de-conteudo.md) | Listas, frases, áudios, licenças |
| [07 – Pontos em aberto](docs/07-pontos-em-aberto.md) | Decisões e o que ainda falta decidir |
| [08 – Construção do app](docs/08-construcao-do-app.md) | Stack, estrutura do repositório, frontend, backend e testes |
| [09 – Revisão crítica](docs/09-revisao-critica-2026-10-24.md) | Revisão independente das premissas (2026-10-24), guardada na íntegra |
| [10 – Andamento](docs/10-andamento.md) | Onde paramos e o próximo passo (comece por aqui ao retomar) |
| [Formatos dos dados](data/README.md) | Cada arquivo de `data/`, campo por campo |
| [Conjunto de referência](data/golden-set/README.md) | 313 frases com gabarito para medir corretor e transcrição |
| [CLAUDE.md](CLAUDE.md) | Acordo de trabalho em par, regras absolutas e memória do projeto |

## Roadmap

| Fase | Entrega |
|---|---|
| 0 | Plano de estudos rodando sem o app. Dell preparado (driver, Docker, HTTPS local). Conjunto de referência. Benchmark de transcrição com gravações suas. Cópia local do VOA Learning English. |
| 1 (MVP) | Drills dos 4 tipos (PT → EN, transformação, pergunta pessoal e frase-ponte), com respostas pré-validadas, correção na hora, estatísticas por tentativa e ciclo de revisão diária (pacote da revisão e retorno aplicado), backup e restauração. Sem LLM, que entra com a conversa. O escopo está em [07](docs/07-pontos-em-aberto.md), item 49. |
| 2 | Shadowing com nota por som, áudio real nos drills, onde houver, e o dicionário de palavras e *phrasal verbs*. |
| 3 | Monólogo 4/3/2, pasta de entrada (Syncthing) e lembretes no app (WebSocket). |
| 4 | Conversa (entrevista, roleplay, livre) com IA local e relatório no fim. |
| 5 | Ditado, HVPT e playlists sem as mãos. |

## Base da pesquisa

Três pesquisas feitas em outubro de 2026: métodos de estudo com evidência, viabilidade da stack de voz local no hardware disponível e fontes de conteúdo gratuitas. As referências estão em cada documento.
