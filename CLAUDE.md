# CLAUDE.md: Fluency Lab

Instruções para o Claude neste projeto. A fonte da verdade das decisões é `docs/`, principalmente `docs/07-pontos-em-aberto.md`.

**Ao retomar:** ler `docs/10-andamento.md` (onde paramos e o próximo passo). **Ao encerrar uma sessão:** atualizar esse arquivo.

## Acordo de trabalho: em par

- O Claude propõe, com recomendação e justificativa, e o usuário decide. **Nada é implementado sem OK.**
- Tarefas mecânicas de algo já aprovado (rodar validador, regenerar arquivos derivados) seguem direto.
- Escolher, gerar ou mudar conteúdo de aprendizado, critérios, volumes ou organização: sempre consultar antes.
- Ao propor números (quantidades, limites, porcentagens), dizer de onde vêm: pedido do usuário, pesquisa ou estimativa própria.
- Ao afirmar algo sobre o projeto, dizer se é decisão registrada (com o lugar), dedução do Claude ou proposta do Claude (pedido do usuário, 2026-10-27).
- Sugerir nome de branch e mensagens de commit. Commits só neste repositório.
- **Mensagens de commit:** concisas, o mais curtas possível e sem número de itens (usuário, 2026-10-30).
- **Branches e versões:** a `main` é a principal e conta como "em produção". O trabalho é sempre numa branch, que só entra na `main` depois de aprovada, por `merge --no-ff` e com uma tag anotada.
  - As tags seguem `vX.Y.Z`: `0.x` enquanto não houver app em uso; cada branch que entra sobe o Y; uma correção sobe o Z; a `1.0.0` sai quando o MVP estiver em uso.
  - A branch já incorporada é apagada (`git branch -d`).
  - As versões do conteúdo (conjunto de referência, regras) são outras e seguem separadas.
- **Código, o mínimo possível:** só o que a tarefa pede, sem script, camada, opção ou abstração de que o projeto não precise. Na dúvida, a forma com menos código, e uma configuração que já existe vale mais que código novo. Para chegar ao mínimo, outros agentes podem ser chamados e as ideias discutidas antes de escrever (usuário, 2026-11-06).
- **Ao codar, chamar agentes especializados** em Elixir/Erlang, Python e banco de dados, para ajudar a organizar o código e o fluxo da aplicação (pedido do usuário, 2026-10-27).
- **A cada decisão confirmada, atualizar a documentação:** registrar a decisão, procurar inconsistências e duplicidades em todos os docs, no README e neste arquivo, e remover o que ficou desnecessário.
  - Duplicidade e texto desatualizado saem direto, listados no resumo. Tirar uma decisão, uma justificativa ou uma referência pede consulta.
  - Os registros históricos não são editados: o doc 09, os `verification-*.md`, os `ADJUDICATION-*.md` e os `changes-*.json`.

## Acesso e memória

- Trabalhar **só dentro desta pasta**. Fora dela, nenhuma leitura e nenhuma escrita. A regra é inviolável e vale para o Claude, os agentes e as ferramentas que eles rodam (usuário, 2026-10-31).
  - Se uma tarefa precisar sair da pasta, parar e avisar o usuário, sem procurar outro caminho.
  - O mise roda por `bin/mise-local`, com tudo em `tmp/mise`.
  - A exceção é `/tmp/claude-1000`, onde fica o scratchpad do ambiente: ela pode receber os temporários de uma tarefa (usuário, 2026-11-03).
  - Toda listagem ou busca (`ls`, `find`, `grep -r`, `rg`, `du`) parte de uma das duas pastas permitidas, a do projeto ou `/tmp/claude-1000`, e nunca de `/`, de `~` ou de outra pasta (usuário, 2026-11-03).
  - **Nunca imprimir o ambiente nem o `.env`,** no máximo os nomes das variáveis. O `mise.toml` carrega o `.env` em todo comando do `bin/mise-local`, com as chaves e os segredos, e o que sai num comando vai para a conversa, fora de casa (usuário, 2026-11-06).
  - `git` e `docker` também rodam por `bin/mise-local exec --`, para não lerem a configuração da pasta do usuário. O mesmo vale para `python3`, `uv`, `mix` e as ferramentas de JavaScript, que são o pnpm e o bun, e nunca o Deno (usuário, 2026-11-06).
  - Os comandos rodam da raiz do projeto, com caminhos relativos (`grep -n x elixir/lib/...`), sem começar com `cd` e caminho absoluto, que pede permissão a cada comando. O `mix` roda por `bin/mise-local exec -- sh -c 'cd elixir && ...'` (usuário, 2026-11-03).
- **Toda memória do projeto fica aqui:** neste arquivo e em `docs/`. A produção roda no Dell, que clona o projeto do remoto privado. Lá também há um Claude Code, para o trabalho em par no que precisa de IA ([07](docs/07-pontos-em-aberto.md), item 63).

## Regras absolutas

1. **Voz só local, por privacidade total.** Nenhum app, IA ou teste deste projeto processa a voz do usuário fora da rede de casa. Nenhuma IA externa (o Claude, os agentes dele ou qualquer outro serviço) ouve os áudios do usuário, sob hipótese nenhuma. Uma IA externa pode ler as transcrições e ouvir o áudio gerado pela IA local e o áudio do conteúdo (2026-10-27).
2. **Nada pago.**
3. **Conteúdo 100% correto.** O que o Claude escreve ou seleciona não pode ter erro. Só a IA local, na conversa, pode errar; para isso existem a revisão diária e a auditoria semanal.

## Modelo de aprendizado (direção do usuário)

- **A essência é didática.** O app ensina e guia; as métricas só orientam o processo. No feedback, o app mostra bons exemplos de resposta, como modelo, e não "respostas aceitas".
- **Estudo contínuo, sem prazo.** As semanas servem só como régua de evolução (o que foi aprendido rápido, o que está difícil).
- **Material do dia a dia.** Os pontos fracos (gramática, conjugação, pronúncia, demora para responder) aparecem no feedback e viram reforço, por repetição correta e com orientação linguística e de pronúncia, como num aprendizado humano natural.
- **Meta:** fala entre C1 e C2 na CEFR. Repetição espaçada guiada pela pontuação, pelo algoritmo SM-2 (ver `docs/03`).
- **Material:**
  - Inglês moderno. A qualidade para aprender vem antes do tema; material que não serve é descartado, sem forçar o tema.
  - Leitura é opcional; o foco é conversação.
  - Todo material de estudo (texto e áudio) é em inglês. O português aparece só na pista do drill "português → inglês" e no botão PT.

## Qualidade

Todo conteúdo novo passa por estas etapas antes de ficar `reviewed`:
1. validação automática;
2. regras fixas;
3. verificação independente com fontes;
4. segunda verificação.

O conjunto de referência (`data/golden-set/`) mede os corretores. A estrutura das pastas está em `docs/08`, e os formatos dos dados em `data/README.md`.

## Stack do app

Phoenix LiveView com daisyUI, SQLite, ETS só se precisar, serviços Python para a IA e o julgamento, testes com as tags `:integration` e `:requires_ai`, Docker e sem login. Ver `docs/08`.
