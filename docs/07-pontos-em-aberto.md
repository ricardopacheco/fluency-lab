# 07 — Pontos em aberto

| # | Ponto | Padrão ou proposta atual |
|---|---|---|
| 1 | O conjunto de referência é a primeira entrega? | **Decidido: sim.** A v0.1 está em [`golden-set/`](../golden-set/README.md). |
| 2 | Importador de dados: formatos e fluxo | Você quer que seja fácil; a discutir |
| 3 | O Mairo conta dentro das 3h? | Assumido que sim (~1h30 para o plano novo) |
| 4 | Ditado, HVPT e playlists sem as mãos entram no app? | Propostos com base na pesquisa |
| 5 | Push-to-talk ou fim de fala automático? | Push-to-talk no início |
| 6 | Destino do backup | **Decidido:** ver o item 37 |
| 7 | Retenção de áudio | Guardar tudo localmente, com limpeza configurável |
| 8 | Modelos finais de transcrição e LLM | Decidir depois do benchmark com a sua voz |
| 9 | Domingo leve com auditoria semanal | Proposto |
| 10 | Nome do projeto | Provisório: Fluency Lab |
| 11 | Habilidade de fazer perguntas em inglês: em que fase entra e com quais formatos | Ideia do usuário, prioridade alta ([03](03-requisitos-do-app.md#perguntas-em-inglês-ideia-do-usuário-prioridade-alta-fase-a-definir)) |
| 12 | IA local via Ollama: escolha, calibração e otimização de modelos | O usuário pode trocar e ajustar modelos; tudo é medido com o conjunto de referência |
| 13 | Design system, protótipos de telas e navegação | A definir juntos, numa sessão dedicada ([08](08-construcao-do-app.md)) |
| 14 | Organização do backend: contextos, *behaviours* + Mox | Proposta em [08](08-construcao-do-app.md#backend-proposta), a alinhar |
| 15 | Login no app | **Decidido: nenhum**, porque o app só roda na rede local |
| 16 | Alcance da regra 1 | **Decidido:** privacidade total da voz no projeto; conversas com pessoas ficam fora do escopo; o EF SET entra só na versão de 2 habilidades |
| 17 | Tabela de intervalos da repetição espaçada | **Decidido:** proposta completa, com valores configuráveis ([03](03-requisitos-do-app.md#repetição-espaçada-guiada-pela-pontuação)) |
| 18 | Quando a pronúncia entra no critério de domínio | **Decidido:** terminações (-s, -ed, contrações) desde o início; o resto em paralelo, como critério no estágio 3 |
| 19 | Regras pré-traduzidas, regras fixas sem IA, autocorreção | **Decidido:** as duas regras foram aceitas; autocorreção gera um lembrete breve e um pedido para repetir |
| 20 | Critério para aprovar um modelo local | Proposta: ensinaria algo errado ≤ 2% **e** deixaria passar ≤ 15%. Decidir quando chegarmos à IA. |
| 21 | Quanto vale, na média do dia, a tentativa em que houve autocorreção | **Decidido: 50**, igual a acertar depois da dica. A repetição pedida em seguida conta normalmente. |
| 22 | Pacote econômico da revisão diária | **Decidido:** revisão diária pelo Claude Code, sem API por padrão, só com o que precisa de revisão ([04](04-revisao-e-confianca.md#pacote-econômico)) |
| 23 | O que é "perto da perfeição" | **Decidido:** fala entre C1 e C2 na CEFR, que vira a base do projeto e da escolha de materiais. Ao chegar lá, o app sugere conversar com nativos, fora do projeto. |
| 24 | Como estimar o nível CEFR da fala localmente | Proposta: descritores do *Companion Volume* + métricas locais + auditoria do Claude sobre as transcrições ([02](02-plano-de-estudos.md#a-escala-cefr-como-base)) |
| 25 | Marcar o nível CEFR nos itens do conjunto de referência | A fazer na próxima versão (hoje há só `core`/`advanced`) |
| 26 | Organização do estudo | **Decidido:** contínuo. As semanas são só linha do tempo, para ver a evolução; o material é do dia a dia; o diagnóstico vem do feedback. |
| 27 | Acordo de trabalho | **Decidido:** em par. O Claude propõe com recomendação e o usuário decide antes de qualquer implementação. A cada decisão confirmada, a documentação é atualizada, sem duplicidade nem texto desatualizado (2026-10-27). Branches e versões: `main` em produção, tags `vX.Y.Z` (2026-10-27). Detalhes no [CLAUDE.md](../CLAUDE.md). |
| 28 | Memória do projeto | **Decidido:** fica toda dentro do repositório (`CLAUDE.md` e `docs/`), porque o projeto vai rodar em outra máquina |
| 29 | Verbos com passado igual à base (read, put, cut…) nas transformações | **Decidido:** entram quando o presente for garantido e tudo estiver correto |
| 30 | Mínimo de material por tema antes de entrar no treino | A definir juntos, depois de validar a amostra |
| 31 | Temas do primeiro material | **Decidido:** rotina e casa; trabalho de dev e entrevista (com mais conteúdo de entrevista e reunião); pessoas e família; comida, clima e lazer. Também ciência e tecnologia. Filosofia fica fora (os clássicos não servem e o Philosophize This! foi descartado). Outras áreas (química, matemática, computação, medicina) podem entrar se houver boa fonte. *Universo em Desencanto* fica fora: o usuário estuda à parte. |
| 32 | Filtro de temas sensíveis nas frases reais | **Decidido:** nenhum. Saber falar de tudo ajuda a se situar em conversas. |
| 33 | Tamanho da lição | **Decidido:** 100 itens (25 de cada tipo), ~28 min pela estimativa do Claude, a confirmar com a medição do app |
| 34 | Verificação antes de o material chegar ao usuário | **Decidido:** sim, com checagens automáticas, verificação independente com fontes e correções |
| 35 | Downloads grandes | **Decidido:** em partes, com uma lista de itens marcados e não marcados para liberar mais depois. Os podcasts da NASA ficam fora. |
| 36 | Critério de material | **Decidido:** inglês moderno; a qualidade para aprender vem antes do tema; o que não serve é descartado. Os clássicos (traduções de 1860–1920) ficam fora. Todo material de estudo é em inglês. |
| 37 | Backup | **Decidido:** Google Drive por enquanto, só com o que é nosso: dados processados, gravações do usuário e o banco. O que vem de fontes públicas não vai para o backup; baixa-se de novo pelo manifesto (`pipeline/manifest.lock.json`) e pelas listas (`pipeline/catalog/`). O SSD externo de 8 TB fica para depois. |
| 38 | O que é o "nível atual" na regra 80/20 | **Decidido:** o nível de **fala** medido pelo app; não contam testes antigos nem o vocabulário passivo. Começa no básico: 80% A1–A2 e 20% B1. O B2 entra quando A1–A2 atingirem domínio. Hoje o nível de cada item é estimado pela palavra mais difícil (listas por nível); a gramática ainda não entra na conta. |
| 39 | Medição de referência do nível | **Decidido:** mês 0 gravado (3 monólogos nos temas fixos) mais o EF SET de 2 habilidades. É só referência, sem certificação ([02](02-plano-de-estudos.md#medição)). |
| 40 | Temas fixos dos monólogos mensais | **Decidido:** *yourself and your work*; *a normal day*; *a recent project or problem* ([02](02-plano-de-estudos.md#medição)) |
| 41 | Frequência do EF SET | **Decidido:** a cada 90 dias, que é o limite da EF ("1 test session every 90 days"; repetir seguido reduz a precisão). O nível de fala vem da medição mensal e do app. |
| 42 | Lembretes | **Decidido:** medição mensal, EF SET (90 dias), prática do dia e gravador. Entrega dentro do app por WebSocket, com painel e SQLite, sem push. Até o app existir, um `.ics` ([03](03-requisitos-do-app.md#lembretes)). Outros lembretes podem entrar. |
| 43 | Normalização do comparador | **Decidido:** *OK* = *okay* e *%* = *percent* viram a mesma forma. *'s* e *'d* ficam listados nas duas formas em cada item ([03](03-requisitos-do-app.md#comparação-das-respostas)). |
| 44 | Didática das contrações | **Decidido:** ficha por contração com forma cheia, IPA, áudio, aproximação escrita para quem fala português (ideia do usuário) e avisos ([03](03-requisitos-do-app.md#contrações-como-soam)). A tabela foi escrita em 2026-10-25: 70 fichas (núcleo + reduções), aproximação americana com forma britânica quando muda muito, áudio depois, no app. As fichas estão `reviewed` desde 2026-10-25, depois de duas verificações (`content/contractions/`). |
| 45 | Frase do Tatoeba com português problemático | **Decidido:** entra na lista de exclusão (`cue_pt_exclude` em `handwritten.json`, com o motivo), e o lugar vai para a próxima frase real |
| 46 | Fontes novas | **Decidido:** Signals and Threads, Short Wave, Elixir Wizards e The Joy of Why ([candidatos](../pipeline/candidates-2026-10-25.md)). Os adaptadores estão prontos e a seleção inicial foi baixada (2026-10-25): 221 episódios, 10,8 GB. O áudio do Short Wave vem do endereço direto, sem a propaganda inserida, por decisão do usuário (`audio_host` em `pipeline/feeds.json`). |
| 47 | Moldes das perguntas pessoais: listas fechadas e regras fixas antes de comparar | **Decidido:** listas fechadas no lugar das lacunas abertas (apêndices A e B de `content/packs/week-01/verification-1.md`), que crescem com as respostas reais. As regras fixas rodam antes dos moldes; se um molde também aceitar a resposta, a tentativa vai para a revisão. São três resultados: certo, errado e não reconhecido. O não reconhecido não conta: o app mostra a estrutura do item como sugestão e pede outra tentativa, que conta normalmente. A tentativa não reconhecida vai para a revisão. Isso foi revisto com a bateria cega, em que 62% das respostas não reconhecidas estavam certas. Entra uma regra fixa nova de ordem (*developer backend*), ligada à R-WO-ADJ-NOUN. Depois da 2ª verificação, o usuário manteve abertas as lacunas de profissão, tarefa, motivo e lugar (2026-10-25), mesmo com 10 erros da bateria cega passando por elas (o `eval_frames.py` lista os de hoje). Com a bateria cega nova (11 de 200 erradas aceitas), o usuário decidiu que toda resposta aceita só por uma lacuna aberta também vai para a revisão diária, e a lição 1 passou a `reviewed`. Um item pode desligar uma regra fixa que não vale no contexto dele ([03](03-requisitos-do-app.md#respostas-pessoais-moldes)). |
| 48 | Dicas de ouro durante a conversa | **Ideia registrada:** o LLM local decide quando e qual dica mostrar, sempre com áudio de nativo. As salvaguardas propostas pelo Claude estão **a decidir** ([03](03-requisitos-do-app.md#conversa)). |
| 49 | Escopo do MVP (Fase 1 do [README](../README.md#roadmap)) | **Em decisão, um ponto por vez.** Tipos de drill: **decidido**, os 4 da lição (PT → EN, transformação, pergunta pessoal e frase-ponte), com a pseudonimização dentro do MVP por causa das respostas pessoais (2026-10-27). A decidir: resposta certa fora da lista, origem da dica, o que o passo 1 da correção mostra, fala ou texto, áudio modelo, fichas de contrações, estatísticas, ouvinte exigente, aparelhos e botão PT nas mensagens da interface. |