# Fluency Lab

Plano de estudos e web app local para praticar **fala em inglês** à exaustão, com correção na hora e métricas de evolução de todas as tentativas.

> **Status:** Fase 0. O [conjunto de referência v0.2](golden-set/README.md), a lição 1 e as fichas de contrações estão prontos e revisados. O app ainda não tem código. O nome do projeto é provisório. O estado em detalhe fica em [10](docs/10-andamento.md).

## Regras absolutas

1. **Voz só local, por privacidade total.** Nenhum app, IA ou teste deste projeto processa a sua voz fora da rede de casa. Nenhuma IA externa (o Claude, os agentes dele ou qualquer outro serviço) ouve os seus áudios, sob hipótese nenhuma; ela pode ler as suas transcrições e ouvir o áudio gerado pela IA local e o do conteúdo. Conversar ao vivo com pessoas fica fora do escopo (você pratica isso por outros meios); o foco aqui é o treino exaustivo com IA.
2. **Nada pago.** Só software livre ou gratuito e conteúdo grátis.
3. **Conteúdo 100% correto.** O material escrito ou selecionado pelo Claude não pode ter erro, e nada entra nos drills sem estar revisado. Só a IA local, na conversa, pode errar; para isso existem a revisão diária e a auditoria semanal.

## Documentos

| Doc | Conteúdo |
|---|---|
| [01 – Perfil e objetivos](docs/01-perfil-e-objetivos.md) | Quem, para quê, onde trava, restrições, dispositivos |
| [02 – Plano de estudos](docs/02-plano-de-estudos.md) | Rotina diária e semanal, alvos, o que fazer antes do app, medição |
| [03 – Requisitos do app](docs/03-requisitos-do-app.md) | Módulos, correção, ouvinte exigente, estatísticas |
| [04 – Revisão e confiança](docs/04-revisao-e-confianca.md) | Modelo em 4 camadas, revisão diária, auditoria semanal, o que sai da rede |
| [05 – Arquitetura](docs/05-arquitetura.md) | Hardware, stack, latência, dados, riscos |
| [06 – Fontes de conteúdo](docs/06-fontes-de-conteudo.md) | Listas, frases, áudios, licenças |
| [07 – Pontos em aberto](docs/07-pontos-em-aberto.md) | Decisões e o que ainda falta decidir |
| [08 – Construção do app](docs/08-construcao-do-app.md) | Phoenix + daisyUI, SQLite, testes, organização do backend |
| [09 – Revisão crítica](docs/09-revisao-critica-2026-10-24.md) | Revisão independente das premissas (2026-10-24), guardada na íntegra |
| [10 – Andamento](docs/10-andamento.md) | Onde paramos e o próximo passo (comece por aqui ao retomar) |
| [Conjunto de referência](golden-set/README.md) | 313 frases com gabarito para medir corretor e transcrição |
| [CLAUDE.md](CLAUDE.md) | Acordo de trabalho em par, regras absolutas e memória do projeto |

## Pastas

| Pasta | Conteúdo |
|---|---|
| `content/rules/` | Biblioteca de regras, revisadas e com fontes, e as verificações |
| `content/linters/` | Regras fixas, sem IA, e a avaliação delas |
| `content/frames/` | Listas fechadas dos moldes das perguntas pessoais |
| `content/contractions/` | Fichas de contrações e as verificações |
| `content/packs/` | Pacotes de material de prática (lições), com as verificações e as baterias de respostas |
| `content/scripts/` | Validação, regras fixas, moldes de resposta e montagem dos pacotes |
| `pipeline/` | Fontes de dados, download e manifesto com checksums; `catalog/` tem as listas marcáveis dos podcasts, baixados em partes |
| `reminders/` | Lembretes provisórios (`.ics`) até o app existir |
| `data/` | Dados baixados e, depois, as suas gravações (`data/recordings/`). Fica fora do git. O backup leva só o que é seu, para um dispositivo local ([07](docs/07-pontos-em-aberto.md), item 37). |

## Roadmap

| Fase | Entrega |
|---|---|
| 0 | Plano de estudos rodando sem o app. Dell preparado (driver, Docker, HTTPS local). Conjunto de referência. Benchmark de transcrição com gravações suas. Cópia local do VOA Learning English. |
| 1 (MVP) | Drills dos 4 tipos (PT → EN, transformação, pergunta pessoal e frase-ponte), com respostas pré-validadas, correção na hora, estatísticas por tentativa e ciclo de revisão diária (pacote da revisão e retorno aplicado), backup e restauração. Sem LLM, que entra com a conversa. O escopo está em [07](docs/07-pontos-em-aberto.md), item 49. |
| 2 | Shadowing com nota por som e áudio real nos drills, onde houver. |
| 3 | Monólogo 4/3/2, pasta de entrada (Syncthing) e lembretes no app (WebSocket). |
| 4 | Conversa (entrevista, roleplay, livre) com IA local e relatório no fim. |
| 5 | Ditado, HVPT e playlists sem as mãos. |

## Base da pesquisa

Três pesquisas feitas em outubro de 2026: métodos de estudo com evidência, viabilidade da stack de voz local no hardware disponível e fontes de conteúdo gratuitas. As referências estão em cada documento.
