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
| Versões | As mais recentes das ferramentas (2026-10-27), menos onde a GPU Pascal do Dell limita: driver 580, CUDA 12 e PyTorch 2.14 ([05](05-arquitetura.md#riscos)) |

## Estrutura do repositório

Decidida pelo usuário em 2026-10-27, para ser aplicada numa branch própria (`chore/estrutura-de-pastas`) depois das decisões antes do app. Até lá, o repositório continua com as pastas de hoje.

```
fluency-lab/
├── README.md        objetivo do projeto, organização e setup (do clone até rodar, com as dependências)
├── CLAUDE.md
├── .claude/agents/  agentes especializados do projeto: Elixir/Erlang, Python e banco de dados
├── docs/            documentação do projeto (decisões e andamento)
├── data/            arquivos de dados, todos commitados: o material, o conjunto de referência,
│                    os catálogos e o manifesto dos downloads, e o CMUdict; o data/README.md documenta os formatos
├── python/          todo o código Python: scripts de conteúdo, conjunto de referência,
│                    pipeline de downloads, lembretes e, depois, os serviços
├── elixir/          o app Phoenix; a documentação gerada pelo Elixir fica na raiz dele
├── devops/          scripts de setup, se forem precisos
├── prototyping/     protótipos e design system: cópias dos Artifacts aprovados e o que mantém a ligação com o Claude Design
├── storage/         dados privados, fora do git (só o .keep): banco, gravações, áudio gerado, backup
└── tmp/             descartável, fora do git (só o .keep): downloads (baixados de novo pelo manifesto) e logs
```

- A organização interna de `python/` e de `elixir/` será decidida passo a passo, com os agentes especializados.
- Os arquivos de `storage/` ficam num serviço compatível com S3, local, usado pelo Elixir e pelo Python; a ferramenta será decidida depois ([05](05-arquitetura.md#dados-e-backup)).

## Frontend

- **Design system, telas e navegação:** definidos **junto com você**, com protótipos antes de codar as telas, depois da reorganização das pastas.
- **Protótipos** (decisão do usuário, 2026-10-27): em Artifacts do Claude, onde o Claude Design vive agora. Um **Design System** (tokens nos temas claro e escuro, tipografia, espaçamento, componentes com prévia), a partir dos temas do daisyUI, e um **Design** com as telas do MVP, no celular (Poco) e no computador (PC). Você comenta na página, e o comentário enviado ao Claude chega à sessão aberta; as versões aprovadas ficam em `prototyping/`. Os Artifacts saem de casa, mas levam só layout e texto da lição, nunca a sua voz.
- **daisyUI e Tailwind:** nas versões mais recentes, conferidas quando o projeto for criado. Até onde sei, o gerador do Phoenix 1.8 já cria projetos com Tailwind v4 e daisyUI.
- **Restrições que o design precisa atender:**
  - Google Chrome atual, no PC e no Android;
  - tela de celular e uso com uma mão, por causa da prática fragmentada;
  - modo escuro;
  - botão grande de gravar, como nos áudios do Instagram: um toque começa, outro termina, e depois você envia ou descarta. O app não detecta sozinho o fim da fala;
  - link discreto da contração para a ficha, porque quase toda resposta tem uma ([03](03-requisitos-do-app.md#contrações-como-soam)).

## Backend

### Contextos com responsabilidade única

Decididos pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 14).

| Contexto | Única responsabilidade |
|---|---|
| `Content` | Carregar e versionar o pacote de conteúdo gerado do repositório ([03](03-requisitos-do-app.md#conteúdo)): itens, regras, fichas de contrações e listas, com fonte e licença. Na carga, pede o áudio modelo e guarda o resultado da checagem e a aprovação do usuário no áudio das fichas. |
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

### Serviços externos atrás de interfaces (behaviours)

Decidido pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 14).

- Cada serviço externo é um *behaviour*: `Judge` e `Speech` no MVP, e o `Tutor` na Fase 4.
- **Implementação real:** HTTP para o serviço Python (ou o Ollama, no `Tutor`).
- **Nos testes de unidade:** Mox. Cada teste diz o que o serviço devolve e confere a chamada; as expectativas ficam isoladas por processo, então os testes rodam em paralelo.
- **No desenvolvimento:** o `Speech` falso transforma o texto digitado nas duas transcrições, e duas versões separadas por `|` simulam a divergência do ouvinte exigente. O `Judge` é o real, porque roda nesta máquina, no Docker.
- **Contratos:** exemplos de chamada e resposta em JSON, guardados no repositório e usados pelos testes dos dois lados (Mox no Elixir e testes do serviço Python), para o falso não se afastar do real.
- A configuração de cada ambiente escolhe a implementação. Assim, toda a regra de negócio é testável aqui, sem IA.

### Testes

- **Ferramenta:** ExUnit, com Mox.
- **Tags:**

  | Tag | Precisa de | Onde roda |
  |---|---|---|
  | (nenhuma) | Nada externo | Aqui e no Dell (`mix test`) |
  | `:integration` | O `Judge` real, no Docker | Aqui |
  | `:requires_ai` | O `Speech` real e, na Fase 4, o `Tutor` | No Dell, com `mix test --include requires_ai` |

  Nesta máquina, `:requires_ai` fica excluída por padrão em `test_helper.exs`. Assim nada fica esquecido como `:skip`: o teste existe e roda no lugar certo.
- **Regressão dos modelos** (`:requires_ai`, no Dell): o benchmark de transcrição com as gravações do usuário (`score_stt.py`) roda de novo a cada troca de modelo de transcrição, e o conjunto de referência a cada troca de modelo ou de prompt do LLM. Os dois comparam as métricas com a última versão aprovada.

### Configuração de regras de negócio

Os parâmetros da repetição espaçada ficam numa configuração editável, nunca espalhados pelo código. Isso inclui a pontuação por tentativa, a conversão da pontuação do dia para a qualidade do SM-2, o fator de facilidade inicial e o mínimo, os critérios de domínio, o teto do pacote de revisão, o número de palavras da dica das frases-ponte, o número de pedidos de repetição e os limites de pausa e de flag. Cada medida guarda os limites com que foi feita. Assim, mudar a regra é editar um valor, não fazer um deploy.

### Cache

ETS só para consultas quentes que forem medidas. Exemplos: as respostas aceitas do drill em andamento, ou o índice do áudio TTS já gerado. O áudio em si fica em disco.

## Para alinhar com você

1. Uma sessão dedicada ao design system e aos protótipos.
