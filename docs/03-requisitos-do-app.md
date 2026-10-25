# 03 — Requisitos do app

## Visão

Web app na rede local, aberta pelo navegador (PC, Poco e iPad), para prática exaustiva de fala com correção na hora e estatísticas de todas as tentativas.

## Módulos

| Módulo | O que faz | Correção |
|---|---|---|
| Drills | Transformação de frase, pergunta pessoal e pista PT → EN | Na hora, com respostas aceitas pré-validadas |
| Shadowing | Protocolo de 5 passos com áudio nativo | Nota por som (o texto é conhecido) |
| Monólogo 4/3/2 | O mesmo tema em 4, 3 e 2 min; também gravações importadas | Relatório no fim |
| Conversa | Simulação de entrevista, roleplay e conversa livre | Relatório no fim, provisório até a revisão |
| Ditado *(proposto)* | Ouvir um áudio novo e escrever | Comparação com a transcrição |
| HVPT *(proposto)* | Identificar os sons-alvo em muitas vozes | Na hora (a resposta é conhecida) |
| Playlists *(proposto)* | MP3 sem as mãos: pista → pausa → resposta | Sem correção |

## Drills

- Pista visual ou sonora → você fala → o app compara com as respostas aceitas.
- As frases variam por tempo verbal, pessoa, polaridade e preposição, e se ligam por conectores.
- Proporção 80/20: 8 frases do dia a dia para 2 avançadas, com o nível dado pela lista CEFR-J.
- O drill de pista PT → EN é a única exceção à regra de usar só inglês.

### Fluxo de correção

1. Se você erra, o app dá uma dica curta (*"since 2020… which tense?"*) e mostra outras formas de dizer a mesma coisa.
2. Você tenta de novo.
3. Se errar outra vez, o app mostra a resposta certa destacada e uma regra curta.
4. Você repete a resposta certa em voz alta, e o app pode pedir mais repetições.
5. O erro entra na repetição espaçada.

Mesmo quando você acerta, o app mostra as outras respostas aceitas.

### Frases-ponte (chunks)

Um banco de frases para começar a falar e ganhar tempo, especialmente em entrevista: *Let me think about that for a second*, *That's a good question*, *What I mean is…*, *The way I see it…*. É praticado como drill, até a frase sair automática.

## Repetição espaçada guiada pela pontuação

**Decidido (modelo do usuário):**
- Todo item (padrão, frase, lição) começa do zero.
- A **pontuação do dia** é a **média** de todas as tentativas daquele dia, arredondada para baixo. Repetir várias vezes no mesmo dia não infla a nota: a primeira tentativa errada também entra na média.
- Quanto menor a pontuação, mais cedo o item volta. Não precisa ser diário.
- Ao chegar a 100%, o espaçamento aumenta. Se a pontuação cair, o item volta a aparecer com mais frequência.
- Os itens vencidos vêm de vários temas, então a sessão já sai intercalada.
- Cada tema tem muitas lições, com muitas formas de dizer a mesma coisa. Assim sobram dados sobre os mesmos tópicos.
- A fila é sempre calculada pelo app, localmente. A revisão do Claude só acrescenta itens vindos da conversa livre.

**Em aberto:** a tabela exata de intervalos ([07](07-pontos-em-aberto.md)).

## Domínio em estágios

| Estágio | Critério para avançar | O que é medido |
|---|---|---|
| 1. Acertar | ≥95% de acerto | A velocidade é registrada, mas ainda não é cobrada |
| 2. Velocidade | Ficar dentro de um tempo-alvo sem cair abaixo de 95% e sem ser menos entendido | Tempo até começar a falar, palavras por minuto |
| 3. Pronúncia | Em aberto ([07](07-pontos-em-aberto.md)) | — |

## Ouvinte exigente

Os serviços online que você testou "entendiam" mesmo quando você falava errado. Aqui vale o contrário:

- Se a transcrição está incerta ou as duas transcrições discordam, o app pede *"Sorry, could you say that again?"* em vez de adivinhar.
- Cada pedido de repetição vira métrica: a **porcentagem de frases entendidas de primeira** mede o quanto você é inteligível.
- Pausas, hesitações e recomeços são dados de fluência, não sujeira a descartar.
- O app não corta você numa pausa. No início será push-to-talk. Detectar o fim da fala sozinho só com tolerância maior para pausas.

## Conversa

- A IA só interrompe como uma pessoa real faria: para pedir que você repita ou para esclarecer algo.
- No fim, um relatório. Você decide se repete ou segue para a próxima.
- O espaço da conversa na rotina cresce à medida que os padrões básicos atingem domínio.
- **Modos:**
  - **Entrevista:** triagem com recrutador, perguntas comportamentais (STAR) e técnicas.
  - **Roleplay:** restaurante, médico, aeroporto, reunião, daily, small talk.
  - **Conversa livre** por tema.

## Shadowing (módulo próprio)

1. Ouvir sem texto.
2. Ouvir com texto.
3. Acompanhar baixinho, com texto.
4. Fazer o shadowing sem texto.
5. Gravar e receber a nota por som.

A velocidade é ajustável: 0,8× ou 1,0×.

## Monólogo 4/3/2 (módulo próprio)

- 1 min de planejamento antes da primeira rodada.
- O mesmo tema três vezes, com 4, 3 e 2 minutos.
- Comparação entre as três versões: velocidade, pausas e erros.
- Também processa as gravações do Poco e do gravador digital que chegam pela pasta de entrada.
- Lembrete do monólogo do dia no celular.

## Perguntas em inglês *(ideia do usuário, prioridade alta, fase a definir)*

**Por que importa:**
- Em português, uma pergunta muitas vezes é só entonação: "Você trabalha aqui?".
- Em inglês ela exige:
  - inversão e do/does/did: *Do you work here?*;
  - a ordem certa da palavra interrogativa;
  - ordem de afirmação nas perguntas indiretas: *Do you know where the room is?*;
  - distinguir pergunta sobre o sujeito de pergunta sobre o objeto: *Who called you?* vs *Who did you call?*;
  - preposição no fim: *Who did you talk to?*.
- Em entrevista, você também precisa **fazer** perguntas: *Do you have any questions for us?*

**Formatos propostos (a analisar):**

| Formato | Como funciona |
|---|---|
| Pergunta reversa | O app dá a resposta e você cria a pergunta: *"I've lived here since 2015."* → *How long have you lived here?* |
| Pergunta por pista | O app indica o que perguntar: *(duração, trabalho atual)* → *How long have you been working there?* |
| Transformação | Uma afirmação vira pergunta de sim/não, pergunta com *wh-*, pergunta indireta e *tag question* |
| Inversão de papéis | Na conversa, você entrevista a IA, incluindo a parte das perguntas para a empresa no fim da entrevista |
| Esclarecimento | *Could you repeat that? What do you mean by…? Sorry, did you say X or Y?* |

O conjunto de referência v0.2 deve ganhar itens só de perguntas.

## Idioma e sotaque

- Interface só em inglês. Cada mensagem e cada explicação tem um botão **"PT"**, com tradução feita pelo LLM local. O uso desse botão vira métrica.
- Sotaque americano por padrão e britânico quando houver: vozes Kokoro US/UK, com a pronúncia comparada ao padrão americano ou britânico.

## Estatísticas (sempre gravadas)

Cada tentativa registra:

- **Contexto:** data, módulo e item.
- **Transcrições:** a de exibição e a de "prova".
- **Resultado:**
  - acerto ou erro, por tipo;
  - quantas tentativas até acertar;
  - **tempo até começar a falar**, que mede a automatização: quanto menos você traduz de cabeça, menor ele fica.
- **Fluência e pronúncia:** palavras por minuto, pausas e nota de pronúncia por som.
- **Apoio usado:** pedidos de repetição e uso da tradução.
- **Áudio:** fica guardado só no servidor local.

Visões:

- **Por item:** a mesma conversa feita 20 vezes vira uma curva de evolução, com os pontos que não melhoram em destaque.
- **Por semana:** erros recorrentes, tipos de erro e progresso nos alvos da semana.
- **Prioridades:** o que mais se repete e o que estagnou.

## Conteúdo

- Fontes reais primeiro. Uma frase gerada por IA leva a marca `ai_generated` e só é usada quando não houver frase real.
- Nada entra nos drills sem o status "revisado".
- Importar novos dados precisa ser fácil. O formato está em [07](07-pontos-em-aberto.md).
- Cada item guarda sua fonte e sua licença.

## Dados

- Backup automático, tudo numa pasta só, fácil de levar para outra máquina e com exportação em formato aberto.
- O áudio fica só no servidor local, com retenção configurável. O padrão é guardar tudo.

## Dispositivos

| Dispositivo | Papel |
|---|---|
| PC | Principal |
| Poco | Prática fragmentada e gravador |
| iPad | Escuta. A gravação no Safari 15 é limitada. |
| Gravador digital | Gravações importadas depois |
