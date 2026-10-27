# 02 — Plano de estudos

## Princípios

O que a pesquisa sustenta:

- **As quatro vertentes de Paul Nation:** um curso equilibrado divide o tempo entre ouvir e ler com foco no sentido, falar e escrever com foco no sentido, estudar a língua e treinar fluência. O plano foca em **produção e fluência**; a entrada vem da escuta (shadowing, ditado e escuta solta).
- **Automatização (DeKeyser):** a habilidade é específica, ou seja, falar treina falar. Os drills precisam ser falados, em tempo real, e a pista deve **obrigar a escolher a forma**: *yesterday* pede um tempo verbal, *since 2020* pede outro.
- **Correção:** nos drills, na hora (dica → nova tentativa → resposta com regra curta → repetir). Na conversa, relatório no fim.
- **Repetição espaçada guiada pela pontuação (modelo do usuário):**
  - Tudo começa do zero.
  - Quanto menor a pontuação, mais o item volta. Ao chegar a 100%, o espaçamento aumenta; se a pontuação cair, ele volta a aparecer mais.
  - A pontuação do dia é a **média** das tentativas, arredondada para baixo.
  - Como os itens vencidos vêm de vários temas, a sessão já sai intercalada.
  - Detalhes em [03](03-requisitos-do-app.md#repetição-espaçada-guiada-pela-pontuação).
- **Shadowing** treina percepção e ritmo, não gramática. Por isso é um módulo próprio.
- **4/3/2** aumenta a velocidade e reduz as pausas. Também é um módulo próprio.
- **HVPT** (ouvir muitas vozes diferentes dizendo os sons-alvo) tem um dos maiores efeitos sobre a percepção dos sons. Funciona melhor combinado com prática de produção.
- **Pronúncia por inteligibilidade:** primeiro o que mais atrapalha a compreensão (tonicidade, ritmo, terminações com função gramatical, formas fracas, entoação de perguntas), depois os pares de vogais, e o *th* por último, porque pesa pouco na compreensão (Munro & Derwing 2006; Derwing, Munro & Wiebe 1998).
- **Frases-ponte (chunks)** decoradas ajudam a começar a falar e a ganhar tempo, o que é essencial em entrevista. *Let me think about that for a second* é um exemplo. Planejar por 1 min antes do monólogo melhora o que é dito (Foster & Skehan 1996).

## A escala CEFR como base

- **Meta final:** fala entre C1 e C2 ([01](01-perfil-e-objetivos.md#objetivos)).
- **Conteúdo marcado por nível.** O vocabulário segue CEFR-J (A1–B2) e Octanove (C1–C2); a gramática segue o English Grammar Profile e o CEFR-J Grammar Profile ([06](06-fontes-de-conteudo.md)).
- **80/20 por nível:** 80% do conteúdo no nível atual e 20% no nível seguinte. O nível sobe quando os padrões do nível atual atingem domínio.
  - **Nível atual** é o nível de **fala** medido pelo app; não contam testes antigos nem o vocabulário que você entende. Começa no básico: 80% A1–A2 e 20% B1.
  - Vocabulário e escuta bons fazem o básico andar rápido: com 100% de acerto o intervalo dobra, e o que já está automático sai da frente em poucos dias.
- **Dois níveis de domínio:**
  - **Por padrão:** primeiro acertar (≥95%), depois ganhar velocidade, depois a pronúncia ([03](03-requisitos-do-app.md#domínio-em-estágios)).
  - **Por nível CEFR:** a maior parte dos padrões do nível dominada, mais a avaliação mensal compatível com os descritores do nível.
- **Avaliação mensal com os descritores da CEFR.** O [*Companion Volume*](https://www.coe.int/en/web/common-european-framework-reference-languages) (Conselho da Europa, gratuito) descreve a produção e a interação oral em cada nível. Ele serve para:
  - a sua autoavaliação;
  - a auditoria do Claude sobre as transcrições.

  O Claude só lê texto. Por isso a nota dele vem junto com as métricas locais de velocidade, pausas e pronúncia, nunca sozinha.

## Orçamento diário (até 3h)

A ideia é praticar o máximo possível; como o dia a dia nem sempre deixa, a meta é de até 3h por dia, e o tempo praticado no dia é uma métrica fundamental ([01](01-perfil-e-objetivos.md#restrições)).

| Bloco | Tempo | O quê |
|---|---|---|
| Prática | até 3h | Os blocos abaixo, em ordem de prioridade |
| Bônus (fora das 3h) | livre | Escuta durante as tarefas de casa |

### Blocos (~90 min, podem ser fragmentados)

Os blocos somam uns 90 min e servem de referência. A distribuição das até 3h entre eles será decidida com os dados de uso (decisão do usuário, 2026-10-27).

| Prioridade | Bloco | Min | Detalhe |
|---|---|---|---|
| 1 | Erros de ontem | 10 | Saem da revisão diária. Você diz a frase a partir da pista **antes** de ouvir o modelo. |
| 1 | Drills de fala | 30 | Transformação, pergunta pessoal, pista PT → EN e frases-ponte. Itens vencidos na repetição espaçada mais o alvo novo da semana. |
| 2 | Pronúncia | 20 | 10 min de HVPT ou pares mínimos do som da semana, mais 10 min de shadowing |
| 2 | Fluência | 20 | Monólogo 4/3/2 (com 1 min de planejamento) ou conversa, roleplay ou entrevista. **O tempo de conversa cresce à medida que os padrões básicos atingem domínio.** |
| 3 | Ditado | 10 | Ouvir um áudio novo, escrever e comparar. Mede a decodificação do som. |

Se o dia apertar, faça só a prioridade 1 (40 min). Pular um dia não quebra nada.

### Bônus (fora das 3h)

- **Escuta solta**, durante as tarefas de casa: os podcasts listados em [06](06-fontes-de-conteudo.md#escuta-solta-bônus).
- **Playlist de drill sem as mãos**, quando o app existir: pista → pausa → resposta modelo, com os alvos da semana e vozes US e UK. Você responde em voz alta enquanto faz outra coisa.

## Ciclo semanal

- **Segunda a sábado:** rotina completa.
- **Domingo:** rotina leve mais a **auditoria semanal** (ver [04](04-revisao-e-confianca.md)). É quando se escolhem os alvos da semana seguinte e você repete a conversa da semana para comparar.
- **O estudo é contínuo, sem prazo.** As semanas são só **linha do tempo**, uma régua para ver a evolução: o que foi aprendido rápido e o que está difícil. Não são uma estrutura de curso.
- **O material é do dia a dia**, organizado por situações e temas. As regras de gramática e pronúncia são a orientação que aparece quando há erro.
- **Os pontos fracos saem do feedback** (erros, demora para responder, pronúncia) e viram reforço com mais material do dia a dia que exercita aquele ponto.
- **O ciclo natural:** repetir até a perfeição. Com a nota perfeita, a repetição espaçada afasta o item e abre espaço para conteúdo novo sobre os mesmos assuntos, com outras palavras e outros sentidos, avançando aos poucos para o inglês avançado.

### Ênfase sugerida na linha do tempo (primeiras 8 semanas)

É só uma referência de ênfase, não um currículo. O que manda é o diagnóstico pelo feedback. Depois disso, a ênfase vai para estruturas mais complexas.

| Sem. | Gramática | Pronúncia |
|---|---|---|
| 1 | Present simple vs continuous, -s da 3ª pessoa, do/does em perguntas e negativas | Sílaba tônica (inclusive cognatos: *deVElop*, *comPUter*) e -s final (/s/, /z/, /ɪz/) |
| 2 | Past simple com os irregulares mais frequentes, did em perguntas e negativas | -ed final (/t/, /d/, /ɪd/) e ritmo: palavras de conteúdo fortes, gramaticais fracas |
| 3 | Present perfect vs past simple (since, for, ago, already, yet, ever) | Contrações e formas fracas: *I've*, *she's*, *have* = /əv/ |
| 4 | Futuro: will, going to e present continuous para planos | i/ɪ (*sheep*/*ship*) |
| 5 | Preposições de tempo e lugar (in/on/at) e to/for | Formas fracas de preposições (*to*, *for*, *at*) e consoante final sem vogal extra (*big*, não "bigui") |
| 6 | Verbo + preposição (*depend on*, *married to*, *interested in*) e padrões com -ing ou to | æ/ɛ (*bad*/*bed*) |
| 7 | Modais (can, could, should, have to, must) e pedidos educados | Entoação de perguntas (sim/não sobe, *wh-* desce) e *can*/*can't* |
| 8 | Conectores (because, so, but, although, when, while, after) e revisão | h vs r no início (*head*/*red*) e, por último, th (θ/ð) |

**Segundo ciclo:** past continuous, present perfect continuous, condicionais 0 a 2, voz passiva, discurso indireto, *used to* e *would*.

## Antes do app existir (Fase 0, já dá para começar)

| Bloco | Como fazer sem o app |
|---|---|
| Pronúncia | YouGlish (a mesma palavra em dezenas de vozes) e Rachel's English para o som da semana |
| Shadowing | VOA Learning English ou 6 Minute English, com a transcrição |
| Fluência | 4/3/2 com o timer do celular, gravando. Depois ouvir as três versões. |
| Ditado | 1 min de VOA: escrever e comparar com a transcrição |

Tudo isso é gravado e ouvido no próprio celular. Nada sai da rede.

## Medição

**A cada tentativa (automático):** as métricas descritas em [03](03-requisitos-do-app.md#estatísticas-sempre-gravadas).

**Mês 0 (linha de base, antes do app):** a primeira rodada da medição mensal, mais o EF SET. Serve só de referência para a régua de evolução; o ponto de partida da fala continua A1–A2.
- Gravar os 3 temas fixos (abaixo) no Poco ou no gravador. O áudio fica em casa; depois vai para `data/recordings/`, que entra no backup.
- Quando a transcrição local estiver pronta, transcrever no Dell e medir velocidade e pausas localmente. O Claude avalia só o texto (as transcrições, nunca o áudio) pelos descritores de fala do *CEFR Companion Volume* (repertório, correção, coerência). A pronúncia fica com o wav2vec2 local.

**Temas fixos dos monólogos** (os mesmos todo mês, para comparar):
1. *Tell me about yourself and your work.*
2. *Describe a normal day in your life, from morning to night.*
3. *Tell me about a project or problem you worked on recently: what happened, and what did you learn?*

**Como gravar:** 1 min para planejar, sem escrever e sem consultar nada; 2 min de fala sem parar nem recomeçar; um arquivo por tema, com a data no nome (por exemplo, `2026-10-25-tema1.m4a`).

**Todo mês:**
- Gravar monólogos de 2 min sobre os mesmos 3 temas e mais 1 tema novo.
- Medir, nessas gravações:
  - palavras por minuto;
  - tamanho médio dos trechos falados sem pausa;
  - pausas no meio da frase. Segundo Tavakoli, Nakatsuhara e Hunter (2020), a velocidade de fala separa melhor os níveis entre A2 e B2; as pausas separam sobretudo o A2 dos demais;
  - acerto nas formas-alvo;
  - porcentagem de frases entendidas de primeira.
- Fora dos monólogos, medir também:
  - acerto no HVPT com vozes que você ainda não treinou;
  - erro no ditado de um áudio novo.

**A cada 3 meses:** fazer o EF SET de 2 habilidades (leitura e escuta), que é gratuito. A EF limita os testes completos a "1 test session every 90 days" e avisa que repetir seguido reduz a precisão ("there is a training effect"), segundo o [FAQ](https://www.efset.org/faq/). O Quick Check (15 min) pode ser feito sem limite, mas é menos preciso. A [versão de 4 habilidades](https://efset.org/4-skill) também é grátis, mas avalia a fala por IA nos servidores da EF, o que a regra 1 não permite. Por isso fica fora do plano.

## Erros típicos de brasileiro (alvos permanentes)

- **Pronúncia:**
  - "th" vira t, d, f ou s.
  - Vogal extra no fim ou no começo: "work-ed", "bigui", "e-school".
  - Pares de vogais: i/ɪ, æ/ɛ, u/ʊ.
  - Falta de schwa.
  - h e r trocados no início da palavra.
  - l final dito como "u".
  - t e d antes de i ditos como "tch" e "dj".
  - Sílaba tônica errada em cognatos.
- **Gramática:**
  - "I work here since 2020" no lugar do present perfect.
  - "I have 30 years" para idade.
  - "Have" para existência: "have many people".
  - Sujeito omitido: "Is raining".
  - Falta de do-support: "You like?".
  - -s da 3ª pessoa esquecido.
  - Preposições: "em" vira in, on ou at; "para" vira to ou for; "depend of"; "married with".
  - **his/her trocados.** Em português, "seu/sua" concorda com o que se possui, não com o dono.
- **Falsos cognatos:** actually, pretend, assist, push, library, parents.
- **Escuta:**
  - Formas fracas: *can* vs *can't*.
  - Palavras que se ligam umas às outras.
  - O t "batido" do americano: *water* soa como "wader".
  - Reduções: *gonna*, *didja*.

## Referências principais

- Nation & Yamamoto, *four strands*; Thai & Boers 2016 e Tran & Saito 2021 (4/3/2); DeKeyser 1997.
- Li 2010 (meta-análise sobre correção); Xu & Zeng 2023 (revisão sistemática sobre o momento da correção, com estudos orais e mediados por computador); Fu & Li 2022 (correção imediata vs atrasada no past tense); Lyster & Saito 2010 (dar pistas para o aluno se corrigir funciona melhor do que só mostrar a forma certa).
- Uchihara, Karas & Thomson 2025 (meta-análise de HVPT); Hamada 2016 e 2018 (shadowing); Kim & Webb 2022 (espaçamento).
