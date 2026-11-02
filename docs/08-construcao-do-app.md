# 08 — Diretrizes para construir o app

> Anotado em 2026-10-24 e atualizado com as decisões de 2026-10-27, antes do código.

## Decidido

| Tema | Decisão |
|---|---|
| Framework | Phoenix com LiveView; o foco é tempo real |
| Componentes de interface | daisyUI (sobre Tailwind) |
| Banco | SQLite (`ecto_sqlite3`) |
| Cache local | ETS, só quando houver necessidade |
| Testes | Automatizados. Os que dependem de IA ficam marcados e não rodam nesta máquina (sem IA); rodam no Dell, que já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). |
| Organização do backend | Módulos com responsabilidade única, em 10 contextos no MVP e o `Tutor` na Fase 4 ([Backend](#backend)) |
| Infra | Docker (padrão do seu perfil) |
| Login | Nenhum: o app só roda na rede de casa |
| Navegador | Google Chrome atual, no PC e no celular (2026-10-27) |
| Elixir e Python | O Elixir é o app: banco, tempo real e interface. O Python cuida da IA e do julgamento das respostas, em serviços HTTP; o julgamento usa o mesmo código do pipeline de conteúdo (2026-10-27, [05](05-arquitetura.md#visão-geral)) |
| Ferramentas locais | Ferramentas de áudio do Linux, como o ffmpeg, e modelos que rodem em CPU podem ser usados para analisar melhor o conteúdo e a fala, sempre na rede de casa (usuário, 2026-10-30) |
| Versões | As mais recentes das ferramentas (2026-10-27), menos onde a GPU Pascal do Dell limita: driver 580, CUDA 12 e PyTorch 2.14 ([05](05-arquitetura.md#riscos)) |

## Estrutura do repositório

Decidida pelo usuário em 2026-10-27 e aplicada na branch `chore/estrutura-de-pastas`. A árvore de pastas, com o que vai em cada uma, fica no [README](../README.md#como-o-projeto-está-organizado).

- **`data/`** é commitado obrigatoriamente; **`storage/`** (dados privados) e **`tmp/`** (descartável) ficam fora do git, só com o `.keep`. Os formatos dos dados ficam no [`data/README.md`](../data/README.md).
- **`python/`** tem todo o código Python, no pacote `fluency`. O núcleo do julgamento (`fluency.judge`: normalizador, regras fixas, moldes e `judge_item`) é o código que o serviço `Judge` usa (item 51); `fluency.paths` reúne os caminhos.
- **`elixir/`** tem o app Phoenix; a documentação gerada pelo Elixir fica na raiz dele. **`devops/`** nasce se forem precisos scripts de setup, e **`prototyping/`** na sessão de design.
- **Docker:** `Dockerfile` e `docker-compose.yml` ficam na raiz (usuário, 2026-10-31). Cada serviço é um alvo do mesmo `Dockerfile`, e o `.dockerignore` é uma lista de permissão, para nada de `storage/` entrar numa imagem. O `app` roda sem root; no Docker rootless, o `.env` põe `APP_USER=0`, porque ali o root do contêiner é o usuário da máquina, e só ele grava em `./storage` (usuário, 2026-11-01). O `app` também lê `./tmp/packs`, sem escrita, como o `judge` (usuário, 2026-11-02).
- **Elixir e Erlang na máquina:** as versões ficam no `mise.toml` e casam com a imagem do Docker. Os comandos rodam por `bin/mise-local`, com tudo em `tmp/mise`.
- **Dependências do Python:** `python/pyproject.toml`, com as versões em `python/uv.lock`. O núcleo só usa a biblioteca padrão, e cada serviço declara as suas num extra.
- **Serviços Python:** ficam em `fluency.services`, um módulo por serviço, só com a camada HTTP. A regra de julgamento continua em `fluency.judge`, para a camada HTTP não entrar no `judge_code_sha256` (proposta dos agentes, na fatia 4). O resto da organização interna de `python/` e de `elixir/` será decidido passo a passo, com os agentes especializados.
- Os arquivos de `storage/` ficam num serviço compatível com S3, local, usado pelo Elixir e pelo Python; a ferramenta será decidida depois ([05](05-arquitetura.md#dados-e-backup)).

## Frontend

- **Design system, telas e navegação:** definidos **junto com você**, com protótipos antes de codar as telas, depois da reorganização das pastas.
- **Protótipos** (decisão do usuário, 2026-10-27): em Artifacts do Claude, onde o Claude Design vive agora. Um **Design System** (tokens nos temas claro e escuro, tipografia, espaçamento, componentes com prévia), a partir dos temas do daisyUI, e um **Design** com as telas do MVP, em desktop, tablet e celular. Você comenta na página, e o comentário enviado ao Claude chega à sessão aberta; as versões aprovadas ficam em `prototyping/`. Os Artifacts saem de casa, mas levam só layout e texto da lição, nunca a sua voz.
- **daisyUI e Tailwind:** nas versões que o gerador do Phoenix 1.8.16 trouxe na criação do projeto: Tailwind 4.3.3 e daisyUI 5.5.20, sem Node.
- **Restrições que o design precisa atender:**
  - Google Chrome atual, no PC e no Android;
  - tela de celular e uso com uma mão, por causa da prática fragmentada;
  - segue o tema do sistema, com troca entre claro e escuro (usuário, 2026-10-30);
  - totalmente responsivo, sem adaptação a um aparelho específico: celular abaixo de 768 px, tablet de 768 a 1023 px e desktop a partir de 1024 px, o padrão do Tailwind (usuário, 2026-10-30);
- **Paleta e fonte** (usuário, 2026-10-30): Dracula no escuro e Alucard no claro, o par oficial, com o roxo como destaque, e Fira Sans no texto e no IPA. Das 12 fontes do Google Fonts testadas contra os 36 caracteres das fichas de contração, seis têm todos: Fira Sans, Source Sans 3, Noto Sans, Charis SIL, Gentium Book Plus e Andika. A Andika ficou de fora porque, por padrão, o *a* dela tem a forma do *ɑ*.
- **Tema no app:** os valores de `prototyping/design-system/tokens.json` ficam em `elixir/assets/css/app.css`, e um teste sem tag falha se os dois divergirem. A fonte fica em `elixir/priv/static/fonts/`, servida pelo próprio app, porque o build do Docker só enxerga `elixir/`. Os nomes das utilidades estão no [README do app](../elixir/README.md).
- **Ícones** (usuário, 2026-10-30): Heroicons, no estilo `outline`.
  - botão grande de gravar, como nos áudios do Instagram: um toque começa, outro termina, e depois você pode ouvir e envia ou descarta. O app não detecta sozinho o fim da fala;
  - link discreto da contração para a ficha, porque quase toda resposta tem uma ([03](03-requisitos-do-app.md#contrações-como-soam));
  - interface em inglês, com o botão PT nas mensagens e explicações ([03](03-requisitos-do-app.md#idioma-e-sotaque)).

### Telas e estados do MVP (lista de partida para a sessão de design)

Levantada pelo Claude a partir das decisões de 2026-10-27; a sessão de design confirma, junta ou separa.

| Tela | O que tem |
|---|---|
| Hoje (entrada) | Tempo praticado no dia e a meta de até 3h, itens que vencem e já feitos, média do dia, o que volta amanhã e as flags a revisar |
| Drill | Pista de cada tipo (texto em português; frase com a pista; pergunta com áudio; situação em português), botão de gravar, enviar ou descartar, e os estados: certo, errado com a dica, não reconhecido (dica ou estrutura), *Sorry, could you say that again?* (até 3 vezes), não entendido, passo 3 (resposta destacada e bons exemplos), repetição em voz alta |
| Ficha de contração | Aberta pelo link discreto: IPA americano e britânico, aproximação, avisos, exemplos e áudio |
| Consulta das fichas | As 70, separadas entre contrações gramaticais e reduções |
| Aprovação do áudio das fichas | Ouvir com o IPA ao lado e marcar "ok" ou "ruim" |
| Por item | A curva da pontuação do dia, o intervalo atual e os indícios (tempo até a primeira palavra, pausas, descartes) |
| Semana | A régua de evolução: tempo por dia, média, regras que mais dispararam, o difícil e o aprendido rápido |
| Revisão das flags | Ouvir o trecho em volta da pausa e marcar "pensando com calma", "dificuldade com o inglês" ou "outro" |
| Revisão diária | Gerar o pacote, ver a prévia do que sai e aplicar o retorno |
| Backup e restauração | Gerar o backup na hora, ver o último automático e restaurar |
| Material | Carregar o pacote de conteúdo e ver a versão em uso |
| Configurações | Os valores do `Settings`, com o histórico |
| Dicionário (Fase 2) | Busca de palavras, *phrasal verbs* e expressões, e o verbete: sentidos, IPA americano e britânico, áudio com o sotaque marcado, exemplos com o botão PT e os botões de busca externa ([03](03-requisitos-do-app.md#dicionário-ideia-do-usuário-fase-2)). Desenhado já, para a navegação ter lugar para ele. |

### Componentes do design system (lista de partida)

Botão de gravar (parado, gravando, enviar ou descartar); cartão da pista por tipo; player de áudio com o selo de voz sintética e a troca entre US e UK; cartão do resultado (certo, errado, não reconhecido, pedido de repetição, não entendido); cartão da dica com o botão PT; resposta destacada e lista de bons exemplos; link discreto da contração; ficha de contração; marcação de flag; indicadores do dia (tempo e meta, média, vencidos); gráfico da curva por item e gráficos da semana; menu lateral e gaveta; barra lateral e cartão de feedback (tablet e desktop); lista compacta de bons exemplos com registro; comparação entre o modelo e a sua gravação; barra de progresso do drill; aprovação do áudio das fichas; verbete do dicionário e palavra tocável no texto (Fase 2).

## Backend

### Contextos com responsabilidade única

Decididos pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 14).

| Contexto | Única responsabilidade |
|---|---|
| `Content` | Carregar e versionar o pacote de conteúdo gerado do repositório ([03](03-requisitos-do-app.md#conteúdo)): itens, regras e fichas de contrações, com fonte e licença. As listas do julgamento ficam só no pacote ([abaixo](#carga-do-pacote)). Na carga, pede o áudio modelo e guarda o resultado da checagem e a aprovação do usuário no áudio das fichas. |
| `Drills` | Conduzir o drill: pista → gravação → julgamento → dica → nova tentativa → bons exemplos, incluindo os pedidos de repetição do ouvinte exigente |
| `Attempts` | Registrar cada tentativa com tudo o que ela grava ([03](03-requisitos-do-app.md#estatísticas-sempre-gravadas)). Calcula pausas e flags a partir dos tempos por palavra que o Python devolve, com os limites em vigor, e guarda a revisão das flags. |
| `Scheduling` | Repetição espaçada: o que volta e quando |
| `Stats` | Montar as visões (hoje, por item, semana). Só lê. |
| `Review` | Gerar o pacote da revisão (só texto), mostrar a prévia e aplicar o retorno |
| `Backup` | Gerar o backup dos dados privados de `storage/` (todo dia, por uma rotina agendada, e sob demanda) e fazer a restauração ([07](07-pontos-em-aberto.md), item 2) |
| `Settings` | Os valores configuráveis, com histórico de versões. Cada tentativa aponta a versão que valia. |
| `Judge` | Falar com o serviço Python de julgamento (item 51) |
| `Speech` | Falar com os serviços de transcrição e de voz; a pronúncia entra na Fase 2 |
| `Tutor` | Falar com o LLM local (Ollama). Não existe no MVP; nasce na Fase 4. |

- **Tempos brutos:** o Python devolve o início e o fim de cada palavra, e o Elixir aplica os limites. Se um limite mudar, as medidas são recalculadas a partir dos tempos guardados, sem rodar os modelos de novo.
- **Mensagens fixas em inglês e português** (o botão PT): no Gettext do Phoenix, sem contexto próprio.

### Carga do pacote

**Decidido pelo usuário em 2026-11-02** ([07](07-pontos-em-aberto.md), item 53):

- O `app` alcança o pacote por um volume só de leitura, `./tmp/packs:/packs:ro`, igual ao do `judge`. `CONTENT_PACK` diz a pasta: `/packs/current` no Docker; na máquina, o padrão é `tmp/packs/current` do repositório.
- A carga é disparada por comando: `mix content.load` na máquina e `bin/fluency_lab eval "FluencyLab.Release.load_content()"` na release, por `docker compose exec app`. A tela Material vem depois e chama a mesma função de `Content`. Não há carga automática ao subir.

**Proposta dos agentes, na fatia 5:**

- **Listas do `Judge`:** lacunas (`slots.json`), léxico, padrões das regras fixas e CMUdict não vão para o banco. Só o serviço de julgamento as usa, e copiá-las criaria uma segunda fonte. Do `linters.json`, a carga guarda só a contagem. Os `frames` de cada item entram, porque são parte da forma do item (regra 5 da carga).
- **Pacote mais antigo que o atual:** recusado, dizendo as duas versões. A volta de propósito pede `--allow-older` (`allow_older: true` na release). Sem isso, um `current` trocado sem querer aposentaria itens em silêncio. Na volta, o item aponta de novo para a versão que já existia, sem criar uma igual, e nada novo se perde.
- **Regras e fichas** são citadas por ID (`rule_ids`, a dica, o feedback e, depois, a aprovação do áudio), então seguem as regras 3 e 4: o ID fica, e o que sai do pacote fica aposentado e volta a ser ativo se voltar. O texto delas é atualizado no lugar, sem versão, porque nenhuma tentativa guarda esse texto, e o texto antigo está no commit da carga.
- **Recusas além das 9 regras:** campo desconhecido em item, regra ou ficha (ele se perderia em silêncio), arquivo sem nenhuma linha, ID repetido, regra citada que não está no pacote, a mesma versão com outro conteúdo e `audio` preenchido numa ficha, enquanto o formato não existir.

### Esquema do conteúdo e do `Settings`

Proposta dos agentes, na fatia 5. As migrações ficam em `elixir/priv/repo/migrations/`.

| Tabela | O que guarda | Por quê |
|---|---|---|
| `content_loads` | Uma linha por carga real: versão, commit, hashes, contagens, a chave de leitura das fichas e o que mudou, por ID | Regra 6. A última é a versão em uso. |
| `content_items` | A identidade do item: ID, tipo, a versão atual e a carga que o aposentou | Regras 3 e 4. A repetição espaçada fica ligada aqui e sobrevive a uma mudança de forma. |
| `content_item_versions` | A forma do item naquele momento | Regra 5. A tentativa aponta para esta tabela. |
| `content_rules`, `content_cards` | As regras e as fichas, com a carga que as aposentou | Ver acima. |
| `settings_versions` | Os valores configuráveis de cada versão | A tentativa guarda o `id` da versão que valia. |

- **A versão do pacote e a do item dizem coisas diferentes:** uma mudança nas lacunas ou nas regras fixas gera um pacote novo sem nenhuma versão nova de item. Por isso, a tentativa precisa guardar as duas.
- **JSON em texto, em vez de mais tabelas,** para `prompt`, `accepted`, `frames`, `examples`, `registers`, `notes`, `source` e afins: são lidos sempre junto com o item, na ordem do pacote (a destacada é a primeira forma neutra), nunca são filtrados e não mudam dentro de uma versão. Seriam mais de 8 tabelas sem nenhuma consulta. Coluna própria só para o que pode virar filtro: tipo, tema e nível. Se o reforço por regra precisar, `json_each` resolve com estes volumes.
- **`Settings` em JSON numa coluna,** em vez de uma coluna por valor: uma coluna nova daria um valor inventado às versões antigas, e a conversão para o SM-2 é uma tabela. Valor novo entra numa migração que grava uma versão nova, e nas antigas ele fica `nil`.
- **A primeira versão do `Settings` nasce na migração,** com os valores escritos por extenso. Toda migração roda uma vez só e no mesmo caminho (app, release e testes), então ninguém vê a tabela vazia.
- **O histórico é protegido no próprio banco:** gatilhos recusam `UPDATE` e `DELETE` em `content_loads`, `content_item_versions` e `settings_versions`, e `DELETE` em `content_items`, `content_rules` e `content_cards`.
- **Índices:** só o único em `(item_id, number)`, além das chaves primárias. As listas são de centenas de linhas, lidas inteiras, e as cargas nunca são apagadas, então as chaves estrangeiras para elas não precisam de índice.

**SQLite** (conferido na fatia 5):

- Todas as tabelas são `STRICT`, que também impede `NULL` em chave primária de texto. `foreign_keys` e WAL são os padrões do `ecto_sqlite3`, e um teste confere.
- **Carga com o app de pé:** o comando no Docker é outro processo sobre o mesmo arquivo. O WAL deixa o app ler durante a carga, e a transação usa `BEGIN IMMEDIATE`, porque um `BEGIN` comum que passa de leitura para escrita falha na hora, sem esperar o `busy_timeout`, se outro processo gravou nesse meio-tempo.
- **`busy_timeout`:** o padrão, de 2 s, basta. A primeira carga levou 95 ms, a recarga sem mudança 8 ms (medido na máquina de desenvolvimento), e a carga que espera outro escritor por mais de 2 s desiste com o banco intacto. O WAL pede que os dois processos estejam na mesma máquina, sem pasta de rede: por isso, o comando roda dentro do contêiner do app.

### Serviços externos atrás de interfaces (behaviours)

Decidido pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 14).

- Cada serviço externo é um *behaviour*: `Judge` e `Speech` no MVP, e o `Tutor` na Fase 4.
- **Implementação real:** HTTP para o serviço Python (ou o Ollama, no `Tutor`).
- **Nos testes de unidade:** Mox. Cada teste diz o que o serviço devolve e confere a chamada; as expectativas ficam isoladas por processo, então os testes rodam em paralelo.
- **No desenvolvimento:** o `Speech` falso transforma o texto digitado nas duas transcrições, e duas versões separadas por `|` simulam a divergência do ouvinte exigente. O `Judge` é o real, porque roda nesta máquina, no Docker.
- **Contratos:** exemplos de chamada e resposta em JSON, guardados no repositório e usados pelos testes dos dois lados (Mox no Elixir e testes do serviço Python), para o falso não se afastar do real. O uso do `Judge`, com os erros e os tempos, está no [README do app](../elixir/README.md#judge).
- A configuração de cada ambiente escolhe a implementação. Assim, toda a regra de negócio é testável aqui, sem IA.

### Testes

- **Python:** pytest, em `python/tests/`, rodando em cópias do repositório dentro de `tmp/pytest`.
- **Elixir:** ExUnit, com Mox.
- **Tags:**

  | Tag | Precisa de | Onde roda |
  |---|---|---|
  | (nenhuma) | Nada externo | Aqui e no Dell (`mix test`) |
  | `:integration` | O `Judge` real, em `JUDGE_URL`; por padrão, `127.0.0.1:8001`, a porta do Docker e da máquina | Aqui, com `mix test --include integration` |
  | `:requires_ai` | O `Speech` real e, na Fase 4, o `Tutor` | No Dell, com `mix test --include requires_ai` |

  As duas tags ficam excluídas por padrão em `test_helper.exs`. Assim nada fica esquecido como `:skip`: o teste existe e roda no lugar certo.
- **Regressão dos modelos** (`:requires_ai`, no Dell): o benchmark de transcrição com as gravações do usuário (`score_stt.py`) roda de novo a cada troca de modelo de transcrição, e o conjunto de referência a cada troca de modelo ou de prompt do LLM. Os dois comparam as métricas com a última versão aprovada.

### Configuração de regras de negócio

Os parâmetros da repetição espaçada ficam numa configuração editável, nunca espalhados pelo código. Isso inclui a pontuação por tentativa, a conversão da pontuação do dia para a qualidade do SM-2, o fator de facilidade inicial e o mínimo, os critérios de domínio, o teto do pacote de revisão, o número de palavras da dica das frases-ponte, o número de pedidos de repetição e os limites de pausa e de flag. Cada medida guarda os limites com que foi feita. Assim, mudar a regra é editar um valor, não fazer um deploy.

O `Settings` começa só com o que o drill usa, e os outros entram quando forem usados (usuário, 2026-11-02): pontuação por tentativa (100, 50 e 0; [03](03-requisitos-do-app.md#repetição-espaçada-guiada-pela-pontuação)), pedidos de repetição (3; [03](03-requisitos-do-app.md#ouvinte-exigente)) e palavras da dica das frases-ponte (2, por estimativa do Claude; [03](03-requisitos-do-app.md#fluxo-de-correção)).

### Cache

ETS só para consultas quentes que forem medidas. Exemplos: as respostas aceitas do drill em andamento, ou o índice do áudio TTS já gerado. O áudio em si fica em disco.

## Para alinhar com você

1. Uma sessão dedicada ao design system e aos protótipos.
