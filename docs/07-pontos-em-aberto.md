# 07 — Pontos em aberto

| # | Ponto | Padrão ou proposta atual |
|---|---|---|
| 1 | O conjunto de referência é a primeira entrega? | **Decidido: sim.** A v0.1 está em [`golden-set/`](../golden-set/README.md). |
| 2 | Importador de dados: formatos e fluxo | Você quer que seja fácil; a discutir |
| 3 | O Mairo conta dentro das 3h? | Assumido que sim (~1h30 para o plano novo) |
| 4 | Ditado, HVPT e playlists sem as mãos entram no app? | Propostos com base na pesquisa |
| 5 | Push-to-talk ou fim de fala automático? | Push-to-talk no início |
| 6 | Destino do backup | A definir (Morefine? HD externo?) |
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
| 27 | Acordo de trabalho | **Decidido:** em par. O Claude propõe com recomendação e o usuário decide antes de qualquer implementação ([CLAUDE.md](../CLAUDE.md)). |
| 28 | Memória do projeto | **Decidido:** fica toda dentro do repositório (`CLAUDE.md` e `docs/`), porque o projeto vai rodar em outra máquina |
| 29 | Verbos com passado igual à base (read, put, cut…) nas transformações | **Decidido:** entram quando o presente for garantido e tudo estiver correto |
| 30 | Mínimo de material por tema antes de entrar no treino | A definir juntos, depois de validar a amostra |