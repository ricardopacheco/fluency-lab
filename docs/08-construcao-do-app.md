# 08 — Diretrizes para construir o app

> Anotado em 2026-10-24, antes do código. O que está marcado como *(proposta)* ainda precisa ser alinhado com você.

## Decidido

| Tema | Decisão |
|---|---|
| Framework | Phoenix com LiveView; o foco é tempo real |
| Componentes de interface | daisyUI (sobre Tailwind) |
| Banco | SQLite (`ecto_sqlite3`) |
| Cache local | ETS, só quando houver necessidade |
| Testes | Automatizados. Os que dependem de IA ficam marcados e não rodam nesta máquina (sem IA); rodam no Dell, que já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). |
| Organização do backend | Módulos com responsabilidade única. Os demais padrões de projeto ainda vamos discutir. |
| Infra | Docker (padrão do seu perfil) |
| Login | Nenhum: o app só roda na rede de casa |
| Navegador | Google Chrome atual, no PC e no celular (2026-10-27) |
| Elixir e Python | O Elixir é o app: banco, tempo real e interface. O Python cuida da IA e do julgamento das respostas, em serviços HTTP; o julgamento usa o mesmo código do pipeline de conteúdo (2026-10-27, [05](05-arquitetura.md#visão-geral)) |
| Versões | As mais recentes das ferramentas (2026-10-27), menos onde a GPU Pascal do Dell limita: driver 580, CUDA 12 e PyTorch 2.14 ([05](05-arquitetura.md#riscos)) |

## Frontend

- **Design system, telas e navegação:** definidos **junto com você**, com protótipos antes de codar as telas.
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
| `Content` | Carregar e versionar o conteúdo: itens, regras, fichas de contrações e listas, com fonte e licença. Na importação, pede o áudio modelo e guarda o resultado da checagem e a aprovação do usuário no áudio das fichas. |
| `Drills` | Conduzir o drill: pista → gravação → julgamento → dica → nova tentativa → bons exemplos, incluindo os pedidos de repetição do ouvinte exigente |
| `Attempts` | Registrar cada tentativa com tudo o que ela grava ([03](03-requisitos-do-app.md#estatísticas-sempre-gravadas)). Calcula pausas e flags a partir dos tempos por palavra que o Python devolve, com os limites em vigor, e guarda a revisão das flags. |
| `Scheduling` | Repetição espaçada: o que volta e quando |
| `Stats` | Montar as visões (hoje, por item, semana). Só lê. |
| `Review` | Exportar o pacote de revisão (só texto), mostrar a prévia e importar o retorno |
| `Settings` | Os valores configuráveis, com histórico de versões. Cada tentativa aponta a versão que valia. |
| `Judge` | Falar com o serviço Python de julgamento (item 51) |
| `Speech` | Falar com os serviços de transcrição e de voz; a pronúncia entra na Fase 2 |
| `Tutor` | Falar com o LLM local (Ollama). Não existe no MVP; nasce na Fase 4. |

- **Tempos brutos:** o Python devolve o início e o fim de cada palavra, e o Elixir aplica os limites. Se um limite mudar, as medidas são recalculadas a partir dos tempos guardados, sem rodar os modelos de novo.
- **Mensagens fixas em inglês e português** (o botão PT): no Gettext do Phoenix, sem contexto próprio.

### IA atrás de interfaces (behaviours)

- Cada serviço de IA (`Speech`, `Tutor`) é um *behaviour* com duas implementações:
  - a **real**, via HTTP para os serviços Python e o Ollama;
  - uma **falsa**, determinística, para testes.
- A configuração de cada ambiente escolhe a implementação.
- Resultado: toda a regra de negócio é testável aqui, sem IA.

### Testes

- **Ferramenta:** ExUnit. Para simular os *behaviours*, proposta de usar Mox.
- **Testes que precisam de IA real:** recebem `@moduletag :requires_ai`.
  - Nesta máquina ficam excluídos por padrão, em `test_helper.exs`: `ExUnit.configure(exclude: [:requires_ai])`.
  - Na máquina com IA, rodam com `mix test --include requires_ai`.
  - Assim nada fica esquecido como `:skip`: o teste existe e roda no lugar certo.
- **O conjunto de referência vira o teste de regressão do `Tutor`** (também com a tag `:requires_ai`). Toda troca de modelo ou de prompt no Ollama roda o conjunto e compara as métricas com a última versão aprovada.

### Configuração de regras de negócio

Os parâmetros da repetição espaçada ficam numa configuração editável, nunca espalhados pelo código. Isso inclui a pontuação por tentativa, as faixas, os intervalos, o fator de dobra, os critérios de domínio, o teto do pacote de revisão, o número de palavras da dica das frases-ponte, o número de pedidos de repetição e os limites de pausa e de flag. Cada medida guarda os limites com que foi feita. Assim, mudar a regra é editar um valor, não fazer um deploy.

### Cache

ETS só para consultas quentes que forem medidas. Exemplos: as respostas aceitas do drill em andamento, ou o índice do áudio TTS já gerado. O áudio em si fica em disco.

## Para alinhar com você

1. *Behaviours* + Mox, ou outra abordagem para isolar os serviços externos.
2. Uma sessão dedicada ao design system e aos protótipos.
