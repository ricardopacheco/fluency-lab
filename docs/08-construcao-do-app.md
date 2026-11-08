# 08 — Diretrizes para construir o app

> Anotado em 2026-10-24, antes do código, e atualizado a cada decisão da construção do app.

## Decidido

| Tema | Decisão |
|---|---|
| Framework | Phoenix com LiveView; o foco é tempo real |
| Componentes de interface | daisyUI (sobre Tailwind) |
| Banco | SQLite (`ecto_sqlite3`) |
| Cache local | ETS, só quando houver necessidade |
| Testes | Automatizados. Os que dependem de IA ficam marcados e não rodam nesta máquina (sem IA); rodam no Dell, que já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). |
| Organização do backend | Módulos com responsabilidade única, em 10 contextos no MVP e o `Tutor` na Fase 4 ([Backend](#backend)) |
| Infra | Docker (padrão do seu perfil). A produção roda no Dell, e o PC e o celular usam o app por ele; o PC é a máquina de desenvolvimento ([07](07-pontos-em-aberto.md), item 63) |
| Login | Nenhum: o app só roda na rede de casa |
| Navegador | Google Chrome atual, no PC e no celular (2026-10-27) |
| Elixir e Python | O Elixir é o app: banco, tempo real e interface. O Python cuida da IA e do julgamento das respostas, em serviços HTTP; o julgamento usa o mesmo código do pipeline de conteúdo (2026-10-27, [05](05-arquitetura.md#visão-geral)) |
| Ferramentas locais | Ferramentas de áudio do Linux, como o ffmpeg, e modelos que rodem em CPU podem ser usados para analisar melhor o conteúdo e a fala, sempre na rede de casa (usuário, 2026-10-30) |
| Versões | As mais recentes das ferramentas (2026-10-27), menos onde a GPU Pascal do Dell limita: driver 580, CUDA 12 e PyTorch 2.14 ([05](05-arquitetura.md#riscos)) |

## Estrutura do repositório

Decidida pelo usuário em 2026-10-27 e aplicada na branch `chore/estrutura-de-pastas`. A árvore de pastas, com o que vai em cada uma, fica no [README](../README.md#organização-do-repositório).

- **`data/`** é commitado obrigatoriamente; **`storage/`** (dados privados) e **`tmp/`** (descartável) ficam fora do git, só com o `.keep`. Os formatos dos dados ficam no [`data/README.md`](../data/README.md).
- **`python/`** tem todo o código Python, no pacote `fluency`. O núcleo do julgamento (`fluency.judge`: normalizador, regras fixas, moldes e `judge_item`) é o código que o serviço `Judge` usa (item 51); `fluency.paths` reúne os caminhos.
- **`elixir/`** tem o app Phoenix; a documentação gerada pelo Elixir fica na raiz dele. **`devops/`** nasce se forem precisos scripts de setup, e **`prototyping/`** na sessão de design.
- **Docker:** `Dockerfile` e `docker-compose.yml` ficam na raiz (usuário, 2026-10-31). Cada serviço é um alvo do mesmo `Dockerfile`, e o `.dockerignore` é uma lista de permissão, para nada de `storage/` entrar numa imagem. O `app` roda sem root; no Docker rootless, o `.env` põe `APP_USER=0`, porque ali o root do contêiner é o usuário da máquina, e só ele grava em `./storage` (usuário, 2026-11-01). O `app` monta só `./storage/db`, e o `s3`, o VersityGW, só `./storage/s3`, sem porta aberta fora da rede do Compose (usuário, 2026-11-06). O `app` também lê `./tmp/packs`, sem escrita, como o `judge` (usuário, 2026-11-02).
- **Elixir e Erlang na máquina:** as versões ficam no `mise.toml` e casam com a imagem do Docker. Os comandos rodam por `bin/mise-local`, com tudo em `tmp/mise`.
- **Fora do Docker,** o `Procfile` da raiz sobe o Judge, a transcrição de teste, o VersityGW e o app, pelo overmind, com a versão fixa no `mise.toml` e o tmux da máquina. O `make_pack`, o `mix setup` e o `mix content.load` ficam fora dele, porque rodam uma vez ou a cada pacote. A produção continua no Docker (usuário, 2026-11-06).
- **As portas** ficam na casa dos 5000, para não conflitar com outros projetos em Elixir: o app na 5000, o Judge na 5001, a transcrição na 5002, o VersityGW na 5003 e o de testes na 5004, as mesmas dentro e fora dos contêineres (usuário, 2026-11-06).
- **O `.env`** é um só, na raiz, separado em três partes comentadas: as variáveis comuns, as do Elixir e as do Python. O `.env.example` traz valores padrão que já funcionam, inclusive as chaves do S3 e o `SECRET_KEY_BASE`, porque o app roda só na rede de casa, e o setup é `cp .env.example .env`, sem script. Para trocar um valor, edita-se o `.env` e reinicia-se o que o usa. O `docker-compose.yml` o lê, e na máquina o `mise.toml` o carrega em todo comando do `bin/mise-local`, para o Elixir e o Python, e repassa as chaves do S3 com os nomes que o VersityGW lê, sem `export`. Sem ele, o mise segue em silêncio, e quem para é o app que precisa de uma variável que falta. Os testes não dependem dele (usuário, 2026-11-06).
- **Dependências do Python:** `python/pyproject.toml`, com as versões em `python/uv.lock`. O núcleo só usa a biblioteca padrão, e cada serviço declara as suas num extra.
- **Serviços Python:** ficam em `fluency.services`, um módulo por serviço, só com a camada HTTP. A regra de julgamento continua em `fluency.judge`, para a camada HTTP não entrar no `judge_code_sha256` (proposta dos agentes, na fatia 4). O resto da organização interna de `python/` e de `elixir/` será decidido passo a passo, com os agentes especializados.
- Os arquivos de `storage/` ficam no VersityGW, o S3 local, usado pelo Elixir, pelo próprio Req, e pelo Python ([05](05-arquitetura.md#dados-e-backup)). A versão fica fixa no `mise.toml` e na imagem do Docker, iguais.
- **JavaScript:** pnpm e bun, pelo `bin/mise-local`, com as versões fixas no `mise.toml` quando a primeira tarefa precisar deles. O Deno não é usado (usuário, 2026-11-06).

## Frontend

- **Design system, telas e navegação:** definidos junto com você na sessão de design de 2026-10-30 (`v0.6.0`), com protótipos antes de codar as telas.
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
| `Storage` | Falar com o S3 local, o VersityGW: enviar, apagar e listar objetos (usuário, 2026-11-06) |
| `Recordings` | As gravações das tentativas no S3: a chave, o envio na transação da tentativa e a limpeza da sobra na subida ([abaixo](#a-voz-na-tentativa); usuário, 2026-11-06) |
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
- **Recusas além das 9 regras:** campo desconhecido em item, regra ou ficha (ele se perderia em silêncio), arquivo sem nenhuma linha, ID repetido, regra citada que não está no pacote, a mesma versão com outro conteúdo e `audio` preenchido numa ficha, enquanto o formato não existir. O `make_pack` recusa os mesmos campos, para um pacote que a carga recusaria não virar o `current` (revisão da fatia 9).
- **A mesma versão com outro conteúdo no `Judge`** (usuário, 2026-11-03): o `make_pack` numera pelas pastas que existem em `tmp/packs/`, então um número apagado pode voltar com outro conteúdo, e o `Judge` o aceitaria. Por isso, o `Judge` informa também o `content_sha256`, e o app compara os dois (regra 8 do [03](03-requisitos-do-app.md#conteúdo)).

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
  - **Contra o `REPLACE`** (usuário, 2026-11-03): ele apaga a linha antiga sem disparar o gatilho de `DELETE`. Por isso, nessas seis tabelas e nas três das tentativas, um gatilho recusa o `INSERT` sobre uma linha que já existe, por qualquer chave única. Assim, a carga e as gravações não usam *upsert*.
  - **A identidade não muda:** o ID e o tipo do item, o ID da regra e a contração da ficha. A versão atual de um item é sempre uma versão dele.
  - **As migrações:** os gatilhos novos estão em `*_protect_history.exs`.
- **Índices:** só o único em `(item_id, number)`, além das chaves primárias. As listas são de centenas de linhas, lidas inteiras, e as cargas nunca são apagadas, então as chaves estrangeiras para elas não precisam de índice.

**SQLite** (conferido na fatia 5):

- Todas as tabelas são `STRICT`, que também impede `NULL` em chave primária de texto. `foreign_keys` e WAL são os padrões do `ecto_sqlite3`, e um teste confere.
- **Carga com o app de pé:** o comando no Docker é outro processo sobre o mesmo arquivo. O WAL deixa o app ler durante a carga, e a transação usa `BEGIN IMMEDIATE`, porque um `BEGIN` comum que passa de leitura para escrita falha na hora, sem esperar o `busy_timeout`, se outro processo gravou nesse meio-tempo.
- **`synchronous` full** (decisão do usuário, 2026-11-02; [07](07-pontos-em-aberto.md), item 61): em `config.exs`, para todos os ambientes, porque o padrão do `ecto_sqlite3`, `normal`, pode perder os últimos commits numa queda de energia. Um teste confere o valor em vigor na conexão. Custo medido na máquina de desenvolvimento, em 2026-11-02, com 1.500 gravações de tentativa em cada modo, em lotes alternados, com o pacote real, em btrfs: mediana de 1,19 ms contra 0,47 ms, p99 de 1,85 ms contra 0,77 ms e máximo de 14,6 ms contra 4,2 ms. Falta medir no Dell e no Morefine, mas uma tentativa por gravação não deve sentir isso.
- **`recursive_triggers`** fica ligado na conexão, em `config.exs`, como reforço contra o `REPLACE`: com ele, o `REPLACE` também dispara o gatilho de `DELETE`. Um teste confere o valor em vigor.
- **A primeira subida da release num arquivo novo** pode registrar `database is locked` antes de reconectar, porque as conexões do pool disputam a criação do banco. O erro é inofensivo (revisão da fatia 9).
- **`busy_timeout`:** o padrão, de 2 s, basta. A primeira carga levou 95 ms, a recarga sem mudança 8 ms (medido na máquina de desenvolvimento), e a carga que espera outro escritor por mais de 2 s desiste com o banco intacto. O WAL pede que os dois processos estejam na mesma máquina, sem pasta de rede: por isso, o comando roda dentro do contêiner do app.

### Esquema das tentativas

Proposta dos agentes, na fatia 6. A migração é `elixir/priv/repo/migrations/*_create_attempts.exs`, e a API está no [README do app](../elixir/README.md#attempts). As regras vêm de [03](03-requisitos-do-app.md#estatísticas-sempre-gravadas) e do [07](07-pontos-em-aberto.md), itens 21, 59 e 61.

| Tabela | O que guarda | Por quê |
|---|---|---|
| `attempts` | Uma linha por gravação enviada, conte ou não: data local, instante em UTC, item, versão, carga, `Settings`, tipo, origem e os dois modelos da transcrição, resultados, achados, motivos de revisão, pontos, as duas transcrições com o tempo de cada palavra e os dados da gravação ([abaixo](#a-voz-na-tentativa)) | A revisão lê as transcrições das até 4 gravações de um item não entendido ([03](03-requisitos-do-app.md#ouvinte-exigente)). |
| `attempt_support_events` | Um apoio usado na tela: dica, bons exemplos, ficha ou botão PT, com a tentativa cujo feedback o mostrou | O que acontece na tela vem depois de gravada a tentativa e não volta. Por ser acréscimo, a tentativa não muda. O botão PT conta uma vez por tentativa, com um índice único parcial (usuário, 2026-11-03). |
| `item_discards` | Um descarte: item, data local e instante | Só a contagem por item ([03](03-requisitos-do-app.md#ouvinte-exigente)). Linha em vez de contador, porque o contador pediria `UPDATE` e perderia o dia. |

**Se conta:** a coluna `counted` é explícita, com `not_counted_reason`, e a nota só olha para ela.

| `not_counted_reason` | Quando |
|---|---|
| (vazio) | Certa ou errada, numa tentativa normal: conta |
| `not_recognized` | Não reconhecida |
| `repeat_request` | As transcrições divergem, e o app pede para repetir |
| `not_understood` | Divergem de novo, esgotados os pedidos |
| `internal_mark` | Não reconhecida ou divergente depois de um erro: a marca interna da revisão |
| `training_repeat` | A repetição em voz alta depois de ver a resposta (`kind`) |
| `end_of_day` | A repetição do fim do dia, julgada à parte (`kind`) |

- **`result`** é `certo`, `errado`, `nao_reconhecido`, `divergente` ou `nao_entendido`, e `display_result` e `proof_result` guardam o que cada transcrição deu, para a revisão e para as "entendidas de primeira". Restrições `CHECK` impedem uma linha incoerente, como uma que conte sem pontos ou com a repetição do fim do dia. Um gatilho amarra o motivo ao resultado, como no `Attempts.Outcome`: `not_recognized` só com `nao_reconhecido`, `repeat_request` com `divergente`, `not_understood` com `nao_entendido` e `internal_mark` com um dos dois primeiros.
- **Os pontos ficam gravados** com a versão do `Settings` que valia, e a nota é a média deles (item 59). Mudar o `Settings` nunca muda uma nota antiga.
- **A carga, e não a versão em texto:** `content_load_id` diz qual carga estava em uso, e a versão sai dela. A mesma versão pode voltar por `--allow-older`, em outra carga. Um veredito de outro pacote (outra versão ou outro `content_sha256`) é recusado na gravação, numa transação que pede a vaga de escrita no começo, então nenhuma carga passa entre a conferência e a escrita (regra 8).
- **`item_id` e `drill_type` junto da versão:** servem às consultas por item e ao histórico sem depender de outra tabela. Um gatilho recusa uma versão ou um tipo que não sejam os do item.
- **Pedidos de repetição** não têm linha de apoio: cada um já é uma tentativa com `repeat_request`, e `support_summary/2` os conta. Assim, a mesma coisa não fica em dois lugares.
- **Revisão diária:** o pacote sai de `review` não vazio, que junta os motivos das duas transcrições, e de `not_counted_reason` em `not_understood` ou `internal_mark`. Os contadores de marcas são uma contagem dessa coluna.
- **Tentativa digitada** (item 61): só com `allow_fake_speech: true`, que existe só em `config/dev.exs` e `config/test.exs`, e a release não lê esses arquivos. É uma chave do app, lida por `Speech.fake_allowed?/0`, e vale também para o cliente da transcrição, que recusa um serviço com `origin: fake` (fatia 1 da voz). Além disso, um gatilho impede origens misturadas num mesmo banco, nos dois sentidos, para um `DATABASE_PATH` trocado falhar alto em vez de misturar os dados. Isso vale desde a primeira linha, e por isso basta olhar a primeira, sem a conta crescer com o histórico.
- **O histórico é protegido no próprio banco:** gatilhos recusam `UPDATE`, `DELETE` e `REPLACE` nas três tabelas.
  - As chaves estrangeiras da versão do item, da carga e do `Settings` apontam para linhas que também não mudam.
  - A do item e a da ficha apontam para uma identidade que não muda, embora o texto da ficha seja atualizado no lugar.
  - O `down` da migração das tentativas recusa, para um *rollback* não apagar o histórico.
- **Fora do log:** a gravação usa `log: false`, porque o log de consultas do Ecto escreve os parâmetros. As transcrições, as palavras, os achados e o nome dos modelos ficam com `redact: true` no esquema e não aparecem num `inspect`. A telemetria do Ecto leva os parâmetros mesmo com `log: false`. Hoje, nenhum *handler* os lê; um *reporter* futuro precisa filtrá-los.
- **Índices:** `(practiced_on, item_id)` para a nota e o que já contou no dia, `(item_id, practiced_on)` para a curva por item, e os das duas tabelas de apoio. Um teste confere o plano das consultas reais, geradas por `Repo.to_sql/2`. As frases já praticadas de um tema são filtradas pelos IDs do tema no banco, sem ler o histórico inteiro. As `{:array, :map}` de `hits` seguem o [motivo acima](#esquema-do-conteúdo-e-do-settings): as regras que mais dispararam saem por `json_each`, filtrando antes pela data.
- **Colunas futuras:** fluência e pronúncia entram por `ALTER TABLE ... ADD COLUMN`, vazias nas tentativas antigas, o que funciona com os gatilhos no lugar, como as da voz ([abaixo](#a-voz-na-tentativa)).
  - **Um valor novo numa lista de `CHECK`** (`drill_type`, `kind`, `not_counted_reason` e o tipo do apoio) pede reconstruir a tabela, porque o SQLite não altera um `CHECK`. A reconstrução desliga as chaves estrangeiras fora da transação e recria os gatilhos e os índices. O retorno da revisão e a contestação ([04](04-revisao-e-confianca.md#4-você-decide-no-final)) também precisam de tabela própria, porque a tentativa não muda; quando vierem, a nota terá de consultá-la.

### A voz na tentativa

Decisões do usuário, 2026-11-06, sobre as propostas do agente de banco na fatia 2a da voz ([07](07-pontos-em-aberto.md), item 62). A migração é `elixir/priv/repo/migrations/20261103200000_speech_models_and_recordings.exs`.

| Tabela | O que guarda | Por quê |
|---|---|---|
| `speech_models` | Um modelo de transcrição como ele rodou: a origem, o nome, a resolução dos tempos e os hashes da configuração e do código do motor | É a versão do modelo de transcrição que toda tentativa grava ([03](03-requisitos-do-app.md#estatísticas-sempre-gravadas)). A tentativa aponta dois, o de exibição e o de prova. |

- **A identidade do modelo inclui os dois hashes:** uma configuração ou um código novo do motor pode mudar o texto, então nasce outra linha, e as tentativas antigas continuam apontando a antiga. Assim, o benchmark e as estatísticas comparam o antes e o depois. A linha nunca muda nem some.
- **As palavras** ficam em `display_words` e `proof_words`, no formato do contrato (`word`, `start_ms`, `end_ms`): `NULL` na tentativa digitada, que não tem tempos, e `[]` na transcrição vazia. As pausas são calculadas na leitura.
- **A gravação, sem o áudio:** `audio_sha256` (o hash do FLAC guardado), `audio_samples_sha256` (o hash das amostras, o mesmo seja qual for a compressão) e `audio_duration_ms`. O teste do esquema só aceita essas três colunas de áudio, para o áudio nunca entrar no banco.
- **A migração** entra por `ADD COLUMN`. O `NOT NULL` dos dois modelos fica num gatilho, porque o SQLite não o aceita numa coluna nova com chave estrangeira, e o `down` recusa, como o das tentativas.
- **O áudio fica no S3 local** (o VersityGW; [05](05-arquitetura.md#dados-e-backup)), num bucket por banco, para o desenvolvimento, os testes e a produção nunca se misturarem. A chave é `attempts/<ano-mês>/<item>/<tentativa>.flac`, com o mês de `practiced_on`, o dia de estudo, que nunca é recalculado.
- **O bucket sai do nome do banco,** sem a extensão e com `_` trocado por `-`, porque o S3 recusa `_`: `fluency-lab`, `fluency-lab-dev-voice` e `fluency-lab-test`. Uma variável própria poderia ligar o banco de desenvolvimento ao bucket da produção, e a limpeza veria todo o áudio de lá como sobra. Um nome que o S3 não aceite impede a subida. Nos testes, cada teste cria o próprio bucket, porque os testes reaproveitam os números das tentativas.
- **Quem cria o bucket é o app, na subida,** e só se o banco ainda não tem tentativa com áudio. Com tentativas e sem bucket, ele não cria: o log registra o erro, e o envio falha com o áudio no aparelho e a mensagem "Recordings can't be saved right now: their storage isn't ready. Nothing was saved." ("As gravações não podem ser guardadas agora: o armazenamento delas não está pronto. Nada foi guardado."), porque tentar de novo não resolve (usuário, 2026-11-06). Um bucket vazio criado em silêncio esconderia uma restauração incompleta.
- **O cliente é o próprio Req,** com `aws_sigv4`, sem dependência nova e sem endereço padrão: sem configuração, nada sai. O endereço e as credenciais vêm de `S3_URL`, `S3_ACCESS_KEY_ID` e `S3_SECRET_ACCESS_KEY`, só pelo `config/runtime.exs`, sem valor padrão; com voz, faltando uma delas, a subida falha, no desenvolvimento e na release (usuário, 2026-11-06). No desenvolvimento com voz, as duas chaves vêm do `.env`, carregado pelo `mise.toml` ([acima](#estrutura-do-repositório)). Os testes usam endereço e chaves fixas próprias e não dependem das variáveis do ambiente. Os erros não carregam o pedido, porque o `inspect` dele mostra o corpo, que é a voz.
- **Ou o áudio vem correto, ou nada fica:**
  1. o Elixir confere o cabeçalho, e o serviço de transcrição decodifica o FLAC e confere o MD5, antes de existir tentativa. O Elixir não decodifica FLAC;
  2. numa transação só, a tentativa é inserida, o objeto sobe com o Content-MD5, que o S3 confere, e só então vem o commit;
  3. se o envio ao S3 falha, nada fica, e o áudio continua no aparelho, para enviar de novo ou descartar.

  O Elixir recusa o FLAC com o MD5 zerado, porque o serviço só confere um MD5 que existe. O envio da gravação roda num processo à parte da tela, para uma aba fechada no meio não deixar sobra. A resposta digitada, que não passa pelo S3 e só existe no desenvolvimento, continua no processo da tela (usuário, 2026-11-06).
- **O tempo do envio:** a transação segura a vaga de escrita do banco do INSERT ao commit, e os outros escritores, como a carga do pacote, esperam até o `busy_timeout` de 2 s. Por isso, o envio tem 500 ms para conectar e 1.000 ms para a resposta, sem nova tentativa; a mediana medida de um envio de 1 MB foi de 7 ms (estimativas e medida do agente de banco, 2026-11-06, a medir no Dell).
- **Depois de uma falha:** se o S3 respondeu com erro, nada foi gravado, e basta desfazer a transação. Se a falha é ambígua (tempo esgotado ou conexão caída), o objeto pode ter ficado: depois de desfazer, ele sai pelo mesmo apagar protegido da limpeza. A conexão recusada também conta como ambígua: o apagar roda, falha do mesmo jeito e deixa uma linha no log, porque separar esse caso pediria mais código (usuário, 2026-11-06). Se o commit falha, o objeto fica para a limpeza da subida, porque num erro de disco a tentativa pode reaparecer quando o banco abre de novo, e um apagar imediato a deixaria sem áudio.
- **A sobra:** uma queda entre o envio e o commit deixa um objeto sem tentativa, que a subida seguinte apaga, antes de a tela aceitar um envio. Uma falha nessa limpeza não impede a subida, e a próxima subida tenta de novo.
  - **Pela chave inteira:** o SQLite dá o mesmo número a uma tentativa depois de uma inserção desfeita (`AUTOINCREMENT` também volta no rollback). Por isso, a limpeza lista o bucket inteiro e confere o mês, o item e o número de cada objeto com o banco. Uma chave fora do padrão nunca é apagada, só contada.
  - **O apagar protegido:** dentro de `BEGIN IMMEDIATE`, confere de novo que nenhuma tentativa reclama a chave e só então apaga. Um envio em andamento segura a vaga de escrita, então nunca se apaga o objeto de uma tentativa prestes a ser gravada.
  - **A trava:** com mais de 10 objetos sem tentativa (estimativa do agente de banco), não apaga nenhum e registra no log. Cada queda deixa no máximo um, então muitos indicam banco e bucket de momentos diferentes.
  - **O tempo:** a listagem de um ano (36.500 objetos, por 100 envios por dia, estimativa do Claude) levou cerca de 1 s no PC de desenvolvimento. A limpeza tem 30 s no total (estimativa do agente de banco).
- **No lugar de uma tentativa, vale o banco:** o envio sobrescreve o que estiver ali, porque um objeto naquela chave não pertence a nenhuma tentativa gravada. O caso quase não ocorre, porque a limpeza da subida tira as sobras antes. O que resta é restaurar o banco e o bucket de momentos diferentes, e por isso os dois são copiados e restaurados juntos.

### Organização de `Drills` e `Speech`

Proposta dos agentes, na fatia 7. O fluxo vem de [03](03-requisitos-do-app.md#fluxo-de-correção) e do [07](07-pontos-em-aberto.md), itens 49, 59 e 61, e a API está no [README do app](../elixir/README.md#drills).

- **`Drills.Session` é pura:** a máquina de estados de um item, sem banco nem rede. `submit/2` recebe a gravação já julgada e devolve a sessão seguinte e os efeitos (o que gravar), sem gravar. Assim, cada caminho do fluxo se testa sem nada externo, e um erro na gravação não faz a sessão andar: quem chama fica com a anterior.
- **`Drills.Session.View` é o que a tela mostra num estado:** só texto de conteúdo revisado ou o que o usuário disse, e nenhuma mensagem fixa. A tela escolhe a mensagem no Gettext por `state`, `type` e `hint.kind`.
- **`Drills` amarra o resto, nesta ordem:**
  1. confere o pacote (versão e `content_sha256`);
  2. transcreve;
  3. julga as duas transcrições;
  4. pede à `Session` a transição;
  5. grava.

  Serviços externos ficam fora da transação, menos o envio do áudio ao S3, que entra nela para a tentativa e o áudio ficarem juntos ou não ficar nenhum ([acima](#a-voz-na-tentativa); usuário, 2026-11-06). A tentativa e o apoio que ela mostra entram numa transação só, que também confere se a sessão ainda está em dia.
- **Uma carga no meio da sessão** (`{:pack_changed, _}`): o que está na tela pode não ser mais o item, e repetir não adiantaria, então o erro é outro, e quem chama pede o próximo.
  - Uma carga entre o julgamento e a gravação dá o mesmo erro.
  - A fila e a abertura do item são lidas numa transação só, para uma carga não aposentar o item entre as duas.
- **Sessão desatualizada** (usuário, 2026-11-03; [03](03-requisitos-do-app.md#fluxo-de-correção)): a sessão guarda o dia e a última tentativa do item que ela viu.
  - **Quando:** na gravação, o dia virou, ou o item tem outra tentativa, vinda de outra aba ou de outro aparelho.
  - **O que acontece:** nada é gravado, e o erro é `{:stale_session, :day_changed | :item_changed}`. A tela avisa e pede o próximo.
  - Descarte e apoio não desatualizam a sessão.
- **A fila e a volta ao item saem de `Attempts.not_counted_by_item/1`:** o que não contou no dia, por item e por motivo. A regra de encerrado fica em `Session.closed_today?/1`, e quem volta a um item no mesmo dia continua com os pedidos e as não reconhecidas já gastos, para a tela e a fila não discordarem. A sessão volta à pista, sem a dica de antes, com uma exceção, abaixo.
- **Sessão perdida depois de um primeiro erro** (reload, celular bloqueado, Wi-Fi; decisão do usuário, 2026-11-02): o item fica na fila de hoje, na frente dos outros e fora de `done`, e reabre em `:hint`, igual à tela original, com a segunda tentativa valendo normalmente. Só no mesmo dia.
  - **Condição** (`Attempts.pending_hint/2`):
    - a última tentativa do item no dia, de qualquer tipo, é a única errada contada do dia;
    - ela foi julgada na carga em uso;
    - não há no dia uma certa contada sem autocorreção (usuário, 2026-11-03).

    Assim, a errada vinda de `:say_again`, `:not_recognized` ou `:self_corrected` retoma; a segunda errada, a marca interna e o acerto, não. Por isso também, uma aba antiga que errou depois do acerto não reabre a dica.
  - **Sem coluna nova:** a tentativa não guarda `after_error`, e "a única errada contada do dia" faz o papel dele. A sessão que atravessa a meia-noite é recusada como desatualizada, então a segunda errada nunca cai noutro dia que a primeira.
  - **Sem gravar nada:** a sessão sai do que a tentativa já guarda (`Session.resume_hint/3`), e o apoio aberto depois cita a tentativa original. A transcrição de prova continua fora da sessão.
  - **Outra carga no meio do dia:** não retoma, e o item fica como já contado, porque a dica pode não valer mais. O mesmo pacote de novo não é outra carga.
- **O `Speech` falso fica em `elixir/lib_dev/`,** como a página `/dev/theme`, compilado só em desenvolvimento e nos testes (`elixirc_paths`, em `mix.exs`), e não entra na imagem, que copia só `elixir/lib`. Na release, `Speech.NotConfigured` devolve erro, e o drill não julga.
- **A fala fora do `inspect`:** `Session` e `View` mostram só o item e o estado, e `Speech.Transcription`, só a origem. O `Audio`, as transcrições, as palavras e o nome dos modelos também ficam fora. A sessão guarda a transcrição de exibição e os `span` enquanto a tela os mostra, e nunca a transcrição de prova nem os vereditos. O relatório de crash do Elixir passa pelo `inspect`; um despejo cru do processo, como o `erl_crash.dump` ou o `~p` do Erlang, mostra os campos. No LiveView, o relatório tem outro caminho, [abaixo](#a-tela-do-drill).

### A tela do drill

Proposta dos agentes, na fatia 8. O desenho vem de `prototyping/esbocos/` e dos componentes de `prototyping/design-system/components/`, e o uso está no [README do app](../elixir/README.md#a-tela-do-drill).

- **Sem voz nesta entrega** ([07](07-pontos-em-aberto.md), item 61): a entrada é um campo de texto, que só existe com o `Speech` falso.
- **`Speech.input_mode/0` diz o que a instalação aceita:** `:typed` no falso, `:audio` no cliente real e `:none` no `NotConfigured`. A tela passa a tratar o `:audio` na fatia 2a da voz. É um *callback* do *behaviour*, e a tela pergunta por `Drills.input_mode/0`. Assim, ela nunca oferece um campo que falharia só no envio, a resposta vem da implementação em uso e não de um teste de ambiente, e o `Speech` real entra com um valor novo, para o áudio.
- **`:done` não tem tela própria:** o item acabou, e o drill segue para o próximo, com o aviso breve da marca interna, se houver, como no `FlowDrill` ([03](03-requisitos-do-app.md#fluxo-de-correção)). Uma tela de `:done` pediria um toque a mais em todo item, e nenhum esboço a desenha.
- **`:self_corrected`:** a tela existe, mas só o detector chega a ela. O lembrete breve (*work → works*) não tem dado ainda.
- **O riscado do passo 3 é um diff por palavras** (`List.myers_difference/2`). Quando menos da metade das palavras da resposta está na fala (estimativa do agente), a tela mostra a modelo e o que foi dito, separados, porque riscar tudo pareceria uma correção que ninguém escreveu.
  - **"É a mesma frase"** segue uma regra só, `Drills.Phrase`, que a sessão também usa: a caixa e a pontuação não contam, hífen e traços valem espaço, e o apóstrofo curvo vale o reto.
- **O trecho marcado** (usuário, 2026-11-03): o `span` do `Judge` é a resposta sem hesitações, com o apóstrofo reto e os espaços colapsados. Por isso, a tela o procura com tolerância: entre as palavras, a fala pode ter espaço, pontuação e *uh*/*um*, e o apóstrofo curvo vale o reto. O que se marca é a fala como foi dita.
- **A barra lateral** ([07](07-pontos-em-aberto.md), item 58) só tem o tema até a resposta aparecer. Depois, traz a ficha, as frases do tema já praticadas e, no passo 3, o cartão de feedback. O cartão usa só os pares `wrong` da regra: o DS pede antes as frases erradas da própria pessoa, mas para elas não existe forma corrigida revisada.
- **As fichas:** o link no feedback chama `Drills.open_card/3` e conta. A barra lateral chama `Content.get_card/1` e não conta. A regra fixa ligada à P-CONTRACTIONS oferece a ficha com um link, e só conta se a pessoa abrir.
- **O botão PT** conta uma vez por tentativa, garantido no banco: fechar e abrir de novo, ou recarregar a página, não é outro apoio. Traz a `rule_pt` e, pelo Gettext, a tradução das mensagens fixas do cartão.
- **Um erro no envio** não anda a sessão nem limpa o campo: repetir é só tocar em *Send*. O aviso do `Judge` sai de `Content.judge_status/0`, que compara a versão e o `content_sha256`, ao abrir cada item, com o LiveView conectado.
- **A fala fora dos logs, na tela:** o `filter_parameters` tem o campo `answer` e cobre o log do evento, em nível `:debug`, e a última mensagem de um crash, porque o `Inspect` de `Phoenix.Socket.Message` aplica o mesmo filtro. Ele não cobre a mensagem do erro nem os argumentos na pilha, que também podem trazer a fala. Como o `GenServer` por baixo é o do LiveView, o `format_status` não é nosso, e o caminho é um tradutor do `Logger`: `FluencyLabWeb.LogPrivacy`, que deixa do relatório só o nome do evento, o módulo da tela, o tipo do erro e a pilha, com a aridade no lugar dos argumentos. Os testes derrubam o LiveView de verdade, com o evento real.
  - **O crash no `mount`:** o tradutor também cobre o relatório do *join*.
  - **A primeira resposta HTTP:** a fala da dica reaberta só é desenhada com o LiveView conectado, para não entrar nela (revisão da fatia 9).
- **O campo só existe com o LiveView conectado:** na primeira resposta, em HTML puro, um Enter antes do JavaScript faria um GET nativo, com o texto na URL, no histórico e nos logs. Sem `phx-change`, nada sai do navegador antes do *Send*, e a recuperação de formulário, que só procura `form[phx-change]`, não reenvia o texto na reconexão.

### A gravação no drill

Decisões do usuário, 2026-11-06, sobre as propostas do agente de Elixir na fatia 2a da voz ([07](07-pontos-em-aberto.md), item 62). O gravador é o gancho `Recorder`, em `elixir/assets/js/recorder.js`.

- **O FLAC é feito no navegador, no *Send*,** com a libflac.js ([05](05-arquitetura.md#captura-de-áudio)). O descartado nunca é codificado, e a biblioteca carrega enquanto a pessoa fala.
- **O Chrome converte para 16 kHz,** com um `AudioContext` nessa taxa. Sem ela, a tela diz que o navegador não grava ali.
- **O tempo conta as amostras,** a partir do primeiro áudio, e não o relógio. A contagem regressiva dos últimos 10 s fica dentro do botão de parar, e no limite de 60 s a tela diz que a gravação parou ali.
- **O *Listen*** toca no aparelho as mesmas amostras que viram o FLAC.
- **O upload** tem no máximo 2.105.536 bytes (60.000 ms × 34 + 64 KiB, a fórmula do contrato da transcrição) e passa por um `validator` de `audio/flac`, porque o `mime` não conhece `.flac`. Quem confere o arquivo de verdade é o `Audio.from_flac/1`. O upload chama o `Drills.submit/3`, como a resposta digitada.
- **A espera pelo último pedaço do áudio** é de até 1 s (estimativa do agente). Ele costuma chegar em milissegundos.
- **A voz liga com `SPEECH_URL`,** também na release. No desenvolvimento, ela é o padrão, pelo `SPEECH_URL` e o `S3_URL` do `.env`, e a resposta digitada fica ao comentar as duas (usuário, 2026-11-06). A voz usa outro banco, `storage/fluency_lab_dev_voice.db`, porque um banco nunca mistura tentativas digitadas e gravadas.
- **"Guardado", e não "gravado", nas mensagens:** "nada foi gravado" seria ambíguo numa tela de gravação.
- **Uma reconexão** não perde a gravação ainda não enviada: o id do gravador sai do item e da última tentativa dele que a sessão viu, e não do `form_key`, que volta a 0 quando o LiveView se reconecta. O id muda quando o banco tem outra tentativa do item ou quando o item muda.
- **A barra de progresso** mostra o envio e, depois, corre sem número até o resultado, porque a parte demorada é a transcrição, e não o envio. O visual é o da barra de progresso do drill, e a variante entra no Design System, em `prototyping/`. Para o leitor de tela, ela diz "Checking your answer…" ("Conferindo a resposta…").
- **A gravação só com zeros** não vai para a revisão: a tela diz que nenhum som foi captado e pede para conferir se o microfone não está no mudo. É o que entrega um microfone mudo no sistema, como no teste do PC, e sem o aviso a gravação muda seria guardada no benchmark e viraria "não reconhecida" no drill (usuário, 2026-11-08). Vale só o zero exato: um limite para "baixo demais" seria um palpite sem dados.
- **O FLAC que não pôde ser preparado:** a mensagem pede para enviar de novo ou gravar outra vez, e não "tentar de novo", para não se confundir com o botão *Try again*, que descarta a gravação.

### O roteiro do benchmark

Decisões do usuário, 2026-11-08, sobre as propostas dos agentes na fatia 2b da voz ([07](07-pontos-em-aberto.md), itens 8 e 62). A tela `/benchmark` grava as 119 frases do [`RECORDING.md`](../data/golden-set/RECORDING.md), lidas exatamente como estão, inclusive com os erros, pelo mesmo gravador do drill. É uma prova para escolher os modelos de transcrição, e não estudo: nada vira tentativa nem conta.

- **As frases chegam ao app por uma cópia,** `elixir/priv/benchmark.jsonl`, com o ID e o texto, gerada pelo `render.py` e lida ao compilar, porque o build do Docker só enxerga `elixir/`. Um teste sem tag confere a cópia com as frases de `stt_risk` do `items.jsonl`. O pacote de conteúdo continua sem o conjunto de referência ([`data/README.md`](../data/README.md)).
- **O áudio fica no bucket do banco, no prefixo `benchmark/`,** com a chave `benchmark/<ID>/<sha256 do texto>.flac`: o sha256 em hexadecimal do texto em UTF-8, como está na cópia. A limpeza da subida só lista `attempts/`, e a criação do bucket só olha as tentativas, então as duas não veem esse prefixo. O backup leva tudo junto, porque o banco e o bucket são copiados juntos.
- **Sem manifesto:** a chave diz a frase e o texto lido, e o FLAC traz a duração e o MD5 das amostras. Se o texto de uma frase mudar no `items.jsonl`, só ela volta a faltar, e o objeto antigo é ignorado; uma mudança só no gabarito (`errors`, `accepted`) não toca o áudio.
- **Regravar sobrescreve.** Guardar a rodada antiga numa segunda rodada, meses depois, se decide se ela vier; os FLAC são arquivos comuns e podem ser copiados antes.
- **O envio confere o cabeçalho do FLAC,** pelo `Audio.from_flac/1`, como no drill, e guarda, sem transcrição. O MD5 das amostras, que só o Python decodifica, é conferido pelo script do benchmark na fatia 4, que recusa o FLAC ruim para ser gravado de novo.
- **A rodada que vale é a da produção,** gravada no celular, no Dell. No celular, o microfone pede HTTPS, e na produção o S3 só liga com o `SPEECH_URL`; os dois chegam na fatia 3.

### O fuso

**Decidido pelo usuário em 2026-11-02** ([07](07-pontos-em-aberto.md), item 61): `APP_TIMEZONE`, com `America/Sao_Paulo` no `.env.example` e no `docker-compose.yml`. O dia vira à meia-noite nesse fuso, e a data é calculada ao gravar, guardada na linha e nunca recalculada. Sem fuso válido, a subida falha, com a mensagem dizendo o que fazer.

**Proposta dos agentes, na fatia 6:** a biblioteca `tzdata`, do Hex, com a atualização pela rede desligada (`config :tzdata, :autoupdate, :disabled`).

- **Por que não o pacote do Debian com `TZ`:** com um nome errado, a libc cai em UTC sem avisar, e o dia viraria na hora errada em silêncio; além disso, só dá para conferir `TZ` mudando o ambiente do processo. Com o `tzdata`, o fuso é um argumento, os dados vão dentro da release, e o teste usa data fixa sem tocar em nada global. O `Dockerfile` não muda.
- **O que fica a cuidar:** a base é a da versão do pacote (hoje a IANA 2026d). Se o Brasil mudar de regra, é `mix deps.update tzdata` e um novo `docker compose up --build`. O app só precisa dela para virar o dia certo, e as datas já gravadas não mudam.
- **Na máquina,** sem a variável, vale `America/Sao_Paulo`, como nos outros padrões locais. Na release, ela é obrigatória.

### Serviços externos atrás de interfaces (behaviours)

Decidido pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 14).

- Cada serviço externo é um *behaviour*: `Judge` e `Speech` no MVP, e o `Tutor` na Fase 4.
- **Implementação real:** HTTP para o serviço Python (ou o Ollama, no `Tutor`).
- **Nos testes de unidade:** Mox. Cada teste diz o que o serviço devolve e confere a chamada; as expectativas ficam isoladas por processo, então os testes rodam em paralelo.
- **No desenvolvimento:** o `Speech` falso transforma o texto digitado nas duas transcrições, e duas versões separadas por `|` simulam a divergência do ouvinte exigente. O `Judge` é o real, porque roda nesta máquina, pelo `uv` ou no Docker.
- **Os limites do pedido ao `Judge`** (resposta, palavra e ID) são configuráveis por variável de ambiente, e o do corpo sai dos outros três (usuário, 2026-11-03). Os valores e o motivo de cada um ficam no [`data/README.md`](../data/README.md).
- **Contratos:** exemplos de chamada e resposta em JSON, guardados no repositório e usados pelos testes dos dois lados (Mox no Elixir e testes do serviço Python), para o falso não se afastar do real. O uso do `Judge` e do `Speech`, com os erros e os tempos, está no [README do app](../elixir/README.md#judge).
- **A transcrição:** o contrato está em [`data/contracts/speech/v1.json`](../data/contracts/speech/v1.json), com fixtures de áudio sintético. O núcleo fica em `fluency.speech`, com o `speech_code_sha256`, como o `judge_code_sha256`, e a camada HTTP em `fluency.services.speech`. O motor roteirizado, para os testes e o desenvolvimento, fica fora da imagem e fora do hash.
- A configuração de cada ambiente escolhe a implementação. Assim, toda a regra de negócio é testável aqui, sem IA.

### Testes

- **Python:** pytest, em `python/tests/`, rodando em cópias do repositório dentro de `tmp/pytest`.
- **Elixir:** ExUnit, com Mox.
- **Tags:**

  | Tag | Precisa de | Onde roda |
  |---|---|---|
  | (nenhuma) | Nada externo | Aqui e no Dell (`mix test`) |
  | `:integration` | O `Judge` real, em `JUDGE_URL` (por padrão, `127.0.0.1:5001`), o serviço de transcrição com o motor roteirizado, em `SPEECH_URL` (por padrão, `127.0.0.1:5002`), e o VersityGW de testes, em `127.0.0.1:5004`, com os dados em `tmp/elixir-test/s3`. O VersityGW do desenvolvimento com voz fica na 5003, com os dados em `storage/s3` | Aqui, com `mix test --include integration` |
  | `:requires_ai` | O `Speech` real e, na Fase 4, o `Tutor` | No Dell, com `mix test --include requires_ai` |

  As duas tags ficam excluídas por padrão em `test_helper.exs`. Assim nada fica esquecido como `:skip`: o teste existe e roda no lugar certo.
- **Regressão dos modelos** (`:requires_ai`, no Dell): o benchmark de transcrição com as gravações do usuário ([acima](#o-roteiro-do-benchmark); `score_stt.py`) roda de novo a cada troca de modelo de transcrição, e o conjunto de referência a cada troca de modelo ou de prompt do LLM. Os dois comparam as métricas com a última versão aprovada.

### Configuração de regras de negócio

Os parâmetros da repetição espaçada ficam numa configuração editável, nunca espalhados pelo código. Isso inclui a pontuação por tentativa, a conversão da pontuação do dia para a qualidade do SM-2, o fator de facilidade inicial e o mínimo, os critérios de domínio, o teto do pacote de revisão, o número de palavras da dica das frases-ponte, o número de pedidos de repetição e os limites de pausa e de flag. Cada medida guarda os limites com que foi feita. Assim, mudar a regra é editar um valor, não fazer um deploy.

O `Settings` começa só com o que o drill usa, e os outros entram quando forem usados (usuário, 2026-11-02): pontuação por tentativa (100, 50 e 0; [03](03-requisitos-do-app.md#repetição-espaçada-guiada-pela-pontuação)), pedidos de repetição (3; [03](03-requisitos-do-app.md#ouvinte-exigente)) e palavras da dica das frases-ponte (2, por estimativa do Claude; [03](03-requisitos-do-app.md#fluxo-de-correção)).

### Cache

ETS só para consultas quentes que forem medidas. Exemplos: as respostas aceitas do drill em andamento, ou o índice do áudio TTS já gerado. O áudio em si fica em disco.
