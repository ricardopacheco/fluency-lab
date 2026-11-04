# 03 — Requisitos do app

## Visão

Web app na rede local, aberta no Google Chrome (PC e Poco), para prática exaustiva de fala com correção na hora e estatísticas de todas as tentativas.

## Módulos

| Módulo | O que faz | Correção |
|---|---|---|
| Drills | Pista PT → EN, transformação de frase, pergunta pessoal e frase-ponte | Na hora, com respostas aceitas e moldes pré-validados |
| Shadowing | Protocolo de 5 passos com áudio nativo | Nota por som (o texto é conhecido) |
| Monólogo 4/3/2 | O mesmo tema em 4, 3 e 2 min; também gravações recebidas pela pasta de entrada | Relatório no fim |
| Conversa | Simulação de entrevista, roleplay e conversa livre | Relatório no fim, provisório até a revisão |
| Ditado *(proposto)* | Ouvir um áudio novo e escrever | Comparação com a transcrição |
| HVPT *(proposto)* | Identificar os sons-alvo em muitas vozes | Na hora (a resposta é conhecida) |
| Playlists *(proposto)* | MP3 sem as mãos: pista → pausa → resposta | Sem correção |

## Drills

- Pista visual ou sonora → você fala → o app compara com as respostas aceitas.
- **Só fala** (decisão do usuário, 2026-10-27): falar treina falar ([02](02-plano-de-estudos.md#princípios)). Digitar existe só na transcrição falsa, para os testes e para o ambiente de desenvolvimento, e não grava estatística de estudo: as tentativas digitadas ficam só num banco de desenvolvimento, com o motor marcado como falso, e o banco real nasce vazio, com a voz (decisão do usuário, 2026-10-30).
- **Áudio modelo** (decisão do usuário, 2026-10-27): voz sintética do Kokoro, gerada na carga do pacote de conteúdo, com a voz americana por padrão e a britânica como opção. O app marca sempre que é voz sintética.
  - **Onde toca:** na pista da transformação e na pergunta pessoal; na resposta destacada do passo 3 e na repetição em voz alta; nos bons exemplos, depois do acerto. As pistas em português (PT → EN e frase-ponte) não têm áudio.
  - **A sua gravação** (decisão do usuário, 2026-10-30): depois do acerto, você pode ouvir a própria fala e comparar com os bons exemplos. Ela toca só na rede de casa.
  - **Checagem:** cada áudio gerado é transcrito pelos dois modelos do [ouvinte exigente](#ouvinte-exigente) e comparado com o texto, e o que não bate não entra. Isso pega palavra trocada ou omitida, não tonicidade nem vogal errada. A regra 1 permitiria uma IA externa ouvir esse áudio, porque é gerado pela IA local, mas as ferramentas do Claude neste projeto não leem áudio. A conferência dos sons pelo dicionário de pronúncia vem com o serviço de fonemas, na Fase 2.
  - **Áudio real** entra na Fase 2: o Tatoeba tem gravação com licença liberada (CC BY-NC-ND 3.0) e texto idêntico para 71 dos 446 textos da lição 1, mas sem o sotaque informado. Outras fontes de áudio real prontas ainda serão pesquisadas.
- As frases variam por tempo verbal, pessoa, polaridade e preposição, e se ligam por conectores.
- Proporção 80/20: 80% no nível atual e 20% no seguinte (ver [Conteúdo](#conteúdo)).
- O drill de pista PT → EN é a única exceção à regra de usar só inglês.

### Fluxo de correção

1. Se você erra, o app dá uma dica curta (ver abaixo), e só a dica.
2. Você tenta de novo.
3. Se errar outra vez, o app mostra a resposta certa destacada, os outros bons exemplos e uma regra curta. A destacada é sempre `neutral` (decisão do usuário, 2026-10-30): a primeira forma aceita neutra; na pergunta pessoal, a resposta modelo do item.
4. Você repete a resposta certa em voz alta, e o app pode pedir mais repetições. Na primeira entrega, é uma repetição só (decisão do usuário, 2026-11-02; o número é estimativa do Claude, sem fonte).
5. O erro entra na repetição espaçada.

**Nova tentativa que não dá para julgar** (decisão do usuário, 2026-10-30): se a tentativa depois do erro não for reconhecida ou as duas transcrições divergirem, o backend grava uma marca interna para a revisão do Claude, que você não vê, e o app mostra só um aviso breve (toast). Na revisão, o Claude vê essas marcas e a solução é decidida em par. A tentativa não conta, o drill segue para o próximo item, e o item volta no dia seguinte. As marcas têm contadores no backend, para a revisão medir essas falhas.

**Sessão perdida na dica** (decisão do usuário, 2026-11-02): se a sessão se perder depois do primeiro erro, porque você saiu da tela, recarregou, o celular bloqueou ou a conexão caiu, o item continua na fila do dia e reabre na dica, com a segunda tentativa valendo normalmente. Assim, uma queda de conexão não vira nota 0.

**Sessão desatualizada** (decisão do usuário, 2026-11-03): se o mesmo item for respondido em outra tela ou em outro aparelho, ou se o dia virar com o item aberto, a resposta seguinte não é gravada. O app avisa brevemente e segue para o próximo item da fila. Assim, uma aba esquecida não grava de novo um item já encerrado nem muda a nota do dia.

Os bons exemplos não aparecem no passo 1, para que a nova tentativa seja de lembrar, e não de ler (decisão do usuário, 2026-10-27). Você os vê depois de acertar, no passo 3 e depois de uma segunda tentativa não reconhecida.

**A dica** (decisão do usuário, 2026-10-27) sai da biblioteca de regras, sem texto novo. Cada regra tem um resumo curto (`reminder`), e cada regra fixa aponta para uma regra.

| Situação | Dica |
|---|---|
| Errado porque uma regra fixa disparou (todos os tipos) | O resumo da regra que disparou, porque fala do erro cometido: *She work at home* → *he/she/it → verb + s* |
| Errado sem regra fixa (só transformação) | O resumo das regras do item |
| Não reconhecido em PT → EN | "Não reconheci essa forma" e o resumo da regra do item |
| Não reconhecido em frase-ponte, que não tem regra | "Não reconheci essa forma" e as primeiras palavras da primeira forma aceita (*Let me…*). O número de palavras fica na configuração; o padrão é 2, por estimativa do Claude. |
| Não reconhecido em pergunta pessoal | A estrutura do item (ver [moldes](#respostas-pessoais-moldes)) |

O resumo é uma pista para você se corrigir, não a resposta, o que funciona melhor do que só mostrar a forma certa (Lyster & Saito 2010, em [02](02-plano-de-estudos.md#referências-principais)). Uma dica escrita por item (*since 2020… which tense?*) pode entrar depois, como campo opcional que substitui o resumo onde ele não bastar; cada uma passaria pelas etapas de qualidade.

Quando você acerta, o app mostra os outros bons exemplos, porque aprender muitas formas de dizer a mesma coisa faz parte da prática ([01](01-perfil-e-objetivos.md#filosofia-de-prática)).

### Autocorreção e lembretes breves

- **Autocorreção no meio da frase** (*"She work… she works"*): o app mostra um **lembrete breve** do tropeço e **pede para repetir** a frase inteira, sem tropeço. A tentativa com autocorreção vale **50**; a repetição seguinte conta normalmente.
- **Lembretes breves** são uma forma de feedback em todo o app: mostram só o contraste, sem a explicação completa. Exemplos: *work → works*, *in Monday → on Monday*.
- Hesitações (*uh*, *um*) são ignoradas antes de tudo: das regras fixas e da comparação com o gabarito.

### Regras: biblioteca revisada e regras fixas

- **Biblioteca de regras revisada.** Cada ponto de gramática tem uma regra curta, escrita e revisada uma vez, em inglês e em português. O botão PT mostra a tradução revisada (ver [Idioma e sotaque](#idioma-e-sotaque)).
- **Regras fixas, sem IA.** Erros clássicos são pegos por regras programadas, com precisão quase total e na hora, antes da lista, dos moldes e, na conversa, do LLM:
  - pergunta sem auxiliar (*Where you work?*);
  - *since/for* + presente simples;
  - *have* + idade;
  - *he/she/it* + verbo sem -s.

  Elas também são testadas com o conjunto de referência.

### Frases-ponte (chunks)

Um banco de frases para começar a falar e ganhar tempo, especialmente em entrevista: *Let me think about that for a second*, *That's a good question*, *What I mean is…*, *The way I see it…*. É praticado como drill, até a frase sair automática.

### Comparação das respostas

- Antes de comparar, o app normaliza a resposta: minúsculas, sem pontuação, contrações sem ambiguidade expandidas (*I'm* → *I am*).
- **Formas que viram a mesma coisa:** *OK* = *okay*; *%* = *percent*.
- **Reticências nas frases-ponte** (decisão do usuário, 2026-10-30): `...` aceita continuação livre, inclusive vazia, e a tentativa também vai para a revisão diária, como numa lacuna aberta.
- **Transcrição vazia** (decisão do usuário, 2026-10-30): não reconhecido em todos os tipos, porque silêncio ou falha do microfone não é erro de inglês.
- **Contrações ambíguas** ficam como estão e cada item lista as duas formas: *'s* (is, has ou posse) e *'d* (would ou had).
- A transcrição pode escrever números como palavra ou como dígito (*one hundred* ou *100*). Os itens listam as duas formas até a saída real da transcrição local ser medida.
- **As regras fixas rodam antes da lista**, em todos os tipos. Se uma disparar, a resposta está errada e o feedback cita a regra.

**Resposta fora da lista e sem regra fixa** (decisão do usuário, 2026-10-27):

| Tipo | Resultado | Por quê |
|---|---|---|
| Transformação | Errado, com o fluxo de correção | A pista pede uma forma específica (22 dos 25 itens da lição 1 aceitam uma só); sair dela é errar a tarefa. |
| PT → EN e frase-ponte | Não reconhecido, como na pergunta pessoal (ver [moldes](#respostas-pessoais-moldes)) | Os dois tipos são abertos: uma frase em português admite várias traduções certas, e uma situação, várias frases-ponte. Marcar errado ensinaria que uma forma certa é errada. |

No não reconhecido vale o mesmo da pergunta pessoal: a tentativa não conta, a seguinte conta normalmente, e a não reconhecida vai para a revisão diária, onde uma forma certa entra na lista e uma errada vira reforço no dia seguinte. Só muda o que aparece entre as tentativas: na pergunta pessoal é a estrutura do item; aqui, a dica (ver [Fluxo de correção](#fluxo-de-correção)). O custo: um erro que as regras fixas não pegam (*I need sleeping*) ganha uma tentativa que não conta.

### Respostas pessoais (moldes)

Uma pergunta pessoal (*What do you do?*) não tem uma resposta só. Por isso cada item tem moldes: padrões com alternativas, trechos opcionais e listas fechadas de palavras (clima, idiomas, comidas, atividades…). Exemplo: `It's [{DEG} ]{WEATHER}.` aceita *It's pretty cold* e recusa *It's very heat*, porque *heat* não está na lista de clima.

A resposta passa por duas etapas, nesta ordem:
1. **Regras fixas.** Se uma disparar, a resposta está errada e o feedback cita a regra (*I have 38 years* → R-BE-AGE). Se um molde também aceitar a resposta, a tentativa vai para a revisão, para descobrir um falso positivo da regra.
2. **Moldes.** Se algum aceitar a resposta, ela está certa.

| Resultado | Quando | O que acontece |
|---|---|---|
| Certo | Um molde aceitou e nenhuma regra disparou | Conta como acerto. Se só uma lacuna aberta fez a resposta casar, a tentativa também vai para a revisão diária (ver abaixo). |
| Errado | Uma regra fixa disparou | Fluxo de correção, com a regra |
| Não reconhecido | Nenhum molde aceitou e nenhuma regra disparou | Não conta. O app diz "não reconheci", mostra a estrutura do item como sugestão e pede outra tentativa, que conta normalmente. A tentativa não reconhecida vai para a revisão diária. |

A pergunta aparece sozinha, e a primeira resposta é livre. A estrutura do item só aparece depois de uma resposta não reconhecida:

> **What do you do?**
> Você: *I teach English at a high school.*
> → Não reconheci. Responda com: *I'm a/an …* ou *I work as a/an …*
> Você: *I'm an English teacher.*
> → Certo (esta conta).

- **Por que o não reconhecido não conta** (revisto em 2026-10-25): na bateria cega, escrita por um agente que não viu os moldes, 266 das 430 respostas não reconhecidas estavam certas. A resposta natural traz contexto e outras estruturas, que nenhum conjunto fechado de moldes cobre. Contar como erro puniria resposta certa. Já a nova tentativa na estrutura garante que um erro seja corrigido na hora.
- **Se a nova tentativa também não for reconhecida:** o app mostra bons exemplos de resposta, que servem de modelo, e pede para você repetir um em voz alta. Essa repetição é treino e não conta. Um item sem nenhuma tentativa contada no dia volta no dia seguinte.
- **Certo por lacuna aberta também vai para a revisão** (decisão do usuário, 2026-10-25).
  - **Lacunas abertas:** profissão, tarefa, empresa e lugar aceitam texto livre, e é por elas que passam as respostas erradas: na bateria cega nova, 11 de 200 (*He's a lawyer very good*, *the datas*).
  - **O que acontece:** quando só uma delas faz a resposta casar, o app diz "certo" e a tentativa também vai para a revisão diária. Se estiver errada, vira reforço no dia seguinte.
  - **Custo:** na bateria cega nova, isso pega as 11 erradas e manda junto 54 das 202 certas reconhecidas (`via_open_slot()` em `python/fluency/judge/frames.py`).
- **Regra fixa desligada no item:** quando uma regra fixa não vale no contexto da pergunta, o item a desliga. No W01-069 (*How many years of experience do you have?*), *I have 8 years* não é erro de idade: a resposta cai em não reconhecido e o app mostra a estrutura.
- **Na revisão diária:** se a resposta estava certa, a forma entra na lista, depois das etapas de qualidade.
- **As listas são dados vivos:** crescem com as respostas reais. A fala livre e variada é treinada na conversa com a IA local.

### Contrações: como soam

Contrações são gramática e também pronúncia. Cada contração tem uma ficha didática para quem não é nativo:
- **Forma cheia:** todas as possíveis, quando há ambiguidade (*I'd* = *I would* ou *I had*; *she's* = *she is* ou *she has*).
- **Som:** IPA (americano e britânico), áudio de modelo e uma aproximação escrita para quem fala português. Exemplos do usuário:
  - *I'd* soa como "Aid";
  - *You'd* soa como "Iúd";
  - *She'd* soa como "Chíd";
  - *He'd* soa como "Ríd", com o R do inglês, como o *h* de *home*;
  - *They'd* soa como "Dêid".
- **Avisos onde a aproximação engana:**
  - O *th* de *they'd* não é "d": é o som do *th* (/ð/), que entra no treino de pronúncia no fim da ordem por inteligibilidade.
  - Antes de consoante, o *d* final quase some (*I'd like*), mas não pode faltar de todo, porque é ele que marca o *would*.
- **Exemplos** em frases do dia a dia e o erro típico (*I like* no lugar de *I'd like*).

A tabela de contrações, as aproximações e a chave de leitura das aproximações são escritas pelo Claude, conferidas em dicionários (Cambridge, Oxford) e passam pelas etapas de qualidade antes de entrar no app.

A tabela está em `data/content/contractions/contractions.json`, e a revisão legível fica em `data/content/contractions/REVIEW.md`. Ela foi escrita em 2026-10-25 e está `reviewed` desde o mesmo dia, depois de duas verificações (`data/content/contractions/verification-1.md` e `verification-2.md`).
- **Escopo:** 70 fichas: 58 contrações gramaticais (be, have, will, would/had, negativas, modal + have, *let's*) e 12 reduções informais (*gonna*, *wanna*, *gotta*, *hafta*, *kinda*, *sorta*, *dunno*, *lemme*, *gimme*, *gotcha*, *outta*, *'cause*), com aviso de registro.
- **Aproximação:** pela pronúncia americana. Uma forma britânica aparece só quando muda muito: *can't* "Ként" / "Kánt", o *r* final, o *t* que não vira "r".
- **Chave de leitura:** o acento marca a sílaba forte, como no português; "â" é o /ʌ/ forte, sem nasal (*doesn't* = "Dâzant"); o "é" também representa o /æ/; o "a" sem acento é a vogal fraca; o "r" entre vogais é o "r" de "caro" (*it'll* = "Íral"); o "g" é sempre o de "gato".
- **Leitura pelas regras do português:** a 2ª verificação mostrou que o brasileiro lê certas letras pelo português ("s" entre vogais = z, "di" = "dji", "m" final nasal). Onde isso engana, a aproximação muda (*mustn't* = "Mâssant") ou a ficha avisa (*didn't*, *I'm*, *gimme*).
- **Áudio:** cada ficha guarda o lugar do áudio (ver "No app", abaixo). Trechos reais do material entram na Fase 2.
- **Validação:** `python/fluency/content/validate_contractions.py`.

**No app** (decisão do usuário, 2026-10-27):
- **Pelo feedback:** a contração vira um link para a ficha quando aparece na resposta destacada, num bom exemplo ou na sua resposta. Quando dispara uma regra fixa ligada à P-CONTRACTIONS (*Yes, I'm.*), a dica traz o link para a ficha, que não abre sozinha para não interromper a dica e só conta como apoio se você abrir (decisão do usuário, 2026-11-02). Como quase toda resposta tem uma contração, o link precisa ser discreto ([08](08-construcao-do-app.md#frontend)).
- **Numa tela de consulta** com as 70 fichas, separadas entre contrações gramaticais e reduções informais.
- **Sem drill próprio:** quando for preciso treinar contrações, elas entram como conteúdo nos 4 tipos de drill, por exemplo uma transformação *I am tired.* + (contraction) → *I'm tired.*
- **Áudio da ficha:** a contração sozinha e os 2 exemplos, na voz do Kokoro. Aqui o som é o próprio conteúdo, e a checagem por transcrição não pega o erro mais provável, porque depois da normalização *I'm* e *I am* são a mesma coisa. Por isso, o áudio só entra na ficha depois que você o ouve, com o IPA ao lado, e marca "ok". O "ruim" é gerado de novo com outra voz; se continuar ruim, a ficha fica sem aquele áudio. Começa pela voz americana (210 áudios); a britânica entra quando você ouvir a dela também.

## Repetição espaçada guiada pela pontuação

**Decidido (modelo do usuário):**
- Todo item (padrão, frase, lição) começa do zero.
- A **pontuação do dia** é a **média** de todas as tentativas daquele dia, arredondada para baixo. Repetir várias vezes no mesmo dia não infla a nota: a primeira tentativa errada também entra na média.
- Quanto menor a pontuação, mais cedo o item volta. Não precisa ser diário.
- Ao chegar a 100%, o espaçamento aumenta. Se a pontuação cair, o item volta a aparecer com mais frequência.
- Os itens vencidos vêm de vários temas, então a sessão já sai intercalada.
- Cada tema tem muitas lições, com muitas formas de dizer a mesma coisa. Assim sobram dados sobre os mesmos tópicos.
- A fila é sempre calculada pelo app, localmente. A revisão do Claude acrescenta os erros que só ela confirma: respostas não reconhecidas ou certas só por lacuna aberta que estavam erradas e, na Fase 4, os erros da conversa.

**Pontuação de cada tentativa e intervalos (decidido; todos os valores são configuráveis):**

| Tentativa | Pontos |
|---|---|
| Certa | 100 |
| Certa com autocorreção no meio da frase | 50 |
| Errada | 0 |
| Repetição obrigatória depois de ver a resposta | Não conta (é treino) |

O cálculo é proporcional às tentativas (decisão do usuário, 2026-10-30; [07](07-pontos-em-aberto.md), item 59): errar e depois acertar dá 50 na média do dia.

**Intervalos pelo algoritmo SM-2** (decisão do usuário, 2026-10-27; Wozniak, [SuperMemo](https://super-memory.com/english/ol/sm2.htm)). A pontuação do dia vira a qualidade *q* do SM-2, de 0 a 5:

| Média do dia (arredondada para baixo) | *q* | Sentido no SM-2 |
|---|---|---|
| 100% | 5 | Resposta perfeita |
| 95–99% | 4 | Certa, depois de hesitar |
| 80–94% | 3 | Certa, com muita dificuldade |
| 50–79% | 2 | Errada, mas a certa parecia fácil |
| 1–49% | 1 | Errada, mas lembrou da certa |
| 0% | 0 | Branco |

- **Fator de facilidade (EF):** cada item tem o seu, que começa em 2,5. Depois de cada dia praticado, EF' = EF + (0,1 − (5 − *q*) × (0,08 + (5 − *q*) × 0,02)), com mínimo de 1,3.
- **Intervalos:** 1 dia, depois 6 dias, depois o intervalo anterior × EF, arredondado para cima.
- **Abaixo de 3:** as repetições do item recomeçam (1 dia, 6 dias…), sem mudar o EF.
- **No fim do dia:** os itens com *q* abaixo de 4 são repetidos até um acerto. Essa repetição é julgada à parte, como no SM-2 original, e não muda a média do dia nem o intervalo (decisão do usuário, 2026-10-30).
- A tabela de conversão é proposta do Claude, a partir das descrições de *q*. Ela, o EF inicial e o mínimo ficam numa configuração, não no código, para serem ajustados depois.

## Domínio em estágios

| Estágio | Critério para avançar | O que é medido |
|---|---|---|
| 1. Acertar | ≥95% de acerto | A velocidade é registrada, mas ainda não é cobrada |
| 2. Velocidade | Ganhar velocidade sem cair abaixo de 95% e sem ser menos entendido. O critério será definido com semanas de dados reais e flags revisadas, porque tempo e pausas são indícios (decisão do usuário, 2026-10-27); até lá, só o estágio 1 é critério. | Tempo até a primeira palavra, palavras por minuto e pausas |
| 3. Pronúncia | Nota de pronúncia (vogais, *th*, entoação) sem perder acerto nem velocidade | Nota por som e prosódia |

**Pronúncia:**
- **Terminações com função gramatical (-s, -ed, contrações como *I've*) contam desde o estágio 1.** Na fala, elas são a própria gramática.
- **O resto da pronúncia** é treinado em paralelo desde o primeiro dia: antes do app, com o YouGlish e o Rachel's English ([02](02-plano-de-estudos.md#antes-do-app-existir-fase-0-já-dá-para-começar)); no app, com o shadowing (Fase 2) e o HVPT (Fase 5). Só vira critério no estágio 3.

## Ouvinte exigente

Os serviços online que você testou "entendiam" mesmo quando você falava errado. Aqui vale o contrário:

- **Duas transcrições** (decisão do usuário, 2026-10-27): dois modelos diferentes transcrevem o mesmo áudio, e cada transcrição passa pelo mesmo julgamento (regras fixas, depois lista ou moldes).
  - Se as duas dão o mesmo resultado, ele vale. Uma divergência que não muda o resultado (*OK* ou *okay*, um *uh* a mais) é ignorada.
  - Se dão resultados diferentes, o app não adivinha: pede *"Sorry, could you say that again?"*. Essa tentativa não conta, e a seguinte conta normalmente.
  - Assim, só se pede repetição quando a divergência muda o resultado, sem marcar um trecho-alvo em cada item.
  - **Limite:** se os dois modelos "corrigirem" o seu erro do mesmo jeito, ninguém percebe. Por isso o par de modelos sai do benchmark com as suas gravações, que mede o erro mantido por modelo ([07](07-pontos-em-aberto.md), item 8), e você pode contestar ([04](04-revisao-e-confianca.md#4-você-decide-no-final)).
  - A confiança do modelo (transcrição "incerta") fica fora do MVP; volta se o benchmark mostrar que ajuda.
  - **Depois de um erro** (decisão do usuário, 2026-10-30): se a nova tentativa divergir, vale a marca interna do [fluxo de correção](#fluxo-de-correção), sem pedidos de repetição.
  - **Se a repetição também divergir** (decisão do usuário, 2026-10-27): o app pede de novo, até 3 vezes (configurável). Se ainda divergir, a tentativa não conta, como na segunda tentativa não reconhecida: o app mostra os bons exemplos com áudio e pede uma repetição em voz alta, que é treino. O item volta no dia seguinte, fica registrado como "não entendido" e vai para a revisão diária do Claude, só com as transcrições das até 4 gravações, nunca com o áudio. O Claude tenta entender onde foi o problema e sugere soluções, inclusive ajustar ou melhorar o item, ou trocá-lo por outro semelhante; a decisão é em par.
- **Entendidas de primeira pelos modelos** (decisão do usuário, 2026-10-27): a porcentagem de tentativas enviadas em que, já na primeira gravação, as duas transcrições deram o mesmo resultado. É um indício, como as pausas: mede o quanto os modelos entendem você, não o quanto uma pessoa entenderia.
  - **Comparação com a voz sintética:** o áudio modelo de cada item passa pelos mesmos dois modelos e pelo mesmo julgamento. Se até ele divergir, o item fica marcado como "difícil para os modelos" e sai da conta, porque o problema não é você.
  - Aparece nas visões por item e por semana e, mais tarde, no critério do estágio 2 do domínio.
- Pausas, hesitações e recomeços são dados de fluência, não sujeira a descartar.
- **Gravação** (decisão do usuário, 2026-10-27): o app não corta você numa pausa e nunca detecta sozinho o fim da fala.
  - Um toque no botão começa a gravação, e outro toque no mesmo botão termina, como nos áudios do Instagram.
  - Depois de terminar, você pode ouvir a gravação (usuário, 2026-10-30) e escolhe enviar ou descartar e gravar de novo (por ruído ou uma interrupção, por exemplo). Só o áudio enviado é a resposta: só ele é analisado e conta.
  - O áudio descartado é apagado na hora, sem análise. Fica só a contagem de descartes por item, como mais um indício.
  - Pausas e silêncios são vistos na análise do áudio enviado, para medir a fluência (ver [Estatísticas](#estatísticas-sempre-gravadas)).
  - **Limite** (usuário, 2026-11-03): a gravação de um drill vai até 60 s. Nos últimos 10 s, o botão mostra a contagem regressiva. Ao chegar ao limite, a gravação para e espera você enviar ou descartar.
  - **Fala longa demais para conferir** (usuário, 2026-11-03): vira não reconhecida e vai à revisão, com a marca `too_long`. A tela diz *"Too long to check. Answer in one or two sentences."*. Uma "palavra" que não é fala, sinal de erro do modelo, recebe a marca `not_speech` e a mensagem *"We couldn't check that answer. Please try again."*.

## Conversa

- **O LLM como pessoa** (direção do usuário, 2026-10-27): o propósito do app é praticar a conversa, então o LLM conversa naturalmente e simula uma pessoa. Confiamos nele e o calibramos aos poucos, por prompt, configuração e ferramentas; as revisões e as regras servem para evitar ou reduzir os erros.
  - **Dois papéis:** como interlocutor, fala com você como uma pessoa falaria; como corretor, aponta os seus erros no relatório do fim. Só o papel de corretor tem as salvaguardas da [camada 2](04-revisao-e-confianca.md#2-ia-local-na-conversa-salvaguardas-nas-correções): correção provisória, regras fixas antes e revisão depois.
  - **Regras no prompt:** o LLM recebe as regras que importam naquela conversa (as do tema, os seus erros mais frequentes e as que dispararam), e não a biblioteca inteira, porque o contexto do modelo de 4B é curto ([05](05-arquitetura.md#ia-local-com-ollama-diretrizes-a-validar)). Uma ferramenta para consultar uma regra é a outra opção, a medir.
  - **Personas:** combinam papel (os modos abaixo), nível CEFR e sotaque (vozes US e UK). O nível segue a regra 80/20: o seu nível atual, com um pouco do próximo ([02](02-plano-de-estudos.md#a-escala-cefr-como-base)).
  - **Calibração medida:** em cada fala do LLM, o app calcula quantas palavras estão acima do nível pedido, pelas listas CEFR-J e Octanove; o papel de corretor é medido pelo conjunto de referência ([07](07-pontos-em-aberto.md), item 20).
  - Quando o LLM for integrado, os ajustes, a calibração e a decisão sobre ferramentas viram uma tarefa própria ([10](10-andamento.md)).
- A IA só interrompe como uma pessoa real faria: para pedir que você repita ou para esclarecer algo.
- No fim, um relatório. Você decide se repete ou segue para a próxima.
- O espaço da conversa na rotina cresce à medida que os padrões básicos atingem domínio.
- **Dicas de ouro (ideia do usuário):** durante a conversa, o LLM local pode acrescentar uma dica curta sobre a fala do dia a dia. Quando e qual dica mostrar fica a critério do LLM, sem regra fixa. Os exemplos sempre vêm com áudio de falante nativo para ouvir. Exemplo do usuário:

  > **Dica de Ouro para Conversação**
  > No inglês falado no dia a dia, quando a palavra seguinte começa com uma consoante, o som do 'd quase desaparece, virando apenas uma mini pausa na fala.
  > - Em "I'd go", você quase não ouve o "d", soa quase como um "Ai-go" bem rápido.
  > - Em "I'd eaten", como a próxima palavra começa com vogal, o "d" se junta a ela: "Ai-díten".

  Notas do Claude sobre o exemplo:
  - A explicação está correta: antes de consoante, o *d* não "explode"; a língua encosta e segura por um instante, e é essa mini pausa que separa *I'd go* de *I go*.
  - O exemplo mostra os dois sentidos de *'d*: *would* em *I'd go* e *had* em *I'd eaten*.
  - No inglês americano, o *t* de *eaten* costuma virar uma parada na garganta ("Ai-dí'n"). "Ai-díten" funciona como aproximação.

  **Salvaguardas propostas pelo Claude (a decidir):**
  - A dica aparece num cartão ao lado da conversa, sem interromper; a conversa só para para pedir repetição.
  - Dica escrita pelo LLM local aparece marcada como provisória e entra na revisão diária do Claude. As dicas aprovadas formam uma biblioteca revisada, que o LLM passa a usar no lugar de escrever de novo: o LLM escolhe quando e qual, e o texto já está revisado. Se uma dica estava errada, o app avisa e mostra a correção.
  - Áudio de nativo: primeiro um trecho real do material local, um "YouGlish local". O TED já traz o tempo de cada fala; nas outras fontes, os tempos saem da transcrição local. Se não houver trecho, usa a voz do Kokoro, marcada como voz sintética.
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
- O lembrete do monólogo é o da medição mensal (ver [Lembretes](#lembretes)).

## Lembretes

**Tipos** (dias, horários e intervalos configuráveis):
- **Medição mensal:** os 3 monólogos fixos e mais 1 tema novo ([02](02-plano-de-estudos.md#medição)).
- **EF SET:** quando completar 90 dias do último resultado registrado. O app guarda o histórico dos resultados e mostra lado a lado o nível de leitura e escuta (EF SET) e o de fala (app), sem tirar média entre eles.
- **Prática do dia:** quantos itens da repetição espaçada vencem hoje.
- **Gravador:** copiar as gravações e carregar a bateria.

**Entrega:**
- Dentro do app. Um agendador no servidor confere os lembretes e manda por WebSocket (LiveView/PubSub) para as abas abertas: aviso na tela e um painel com os pendentes.
- Não é app mobile: sem push notification, certificados de push ou serviços externos. Se nenhuma aba estiver aberta, o lembrete espera no painel.
- Lembretes, histórico e adiamentos ficam no SQLite, para sobreviver a reinícios. ETS só como cache, se precisar.
- Ações: feito, adiar, pular.

**Até o app existir:** o arquivo `data/reminders/fluency-lab.ics`, gerado por `python/fluency/reminders/make_ics.py`, adicionado ao calendário do celular.

## Perguntas em inglês *(ideia do usuário, prioridade alta)*

**Por que importa:**
- Em português, uma pergunta muitas vezes é só entonação: "Você trabalha aqui?".
- Em inglês ela exige:
  - inversão e do/does/did: *Do you work here?*;
  - a ordem certa da palavra interrogativa;
  - ordem de afirmação nas perguntas indiretas: *Do you know where the room is?*;
  - distinguir pergunta sobre o sujeito de pergunta sobre o objeto: *Who called you?* vs *Who did you call?*;
  - preposição no fim: *Who did you talk to?*.
- Em entrevista, você também precisa **fazer** perguntas: *Do you have any questions for us?*

**Como entra** (decisão do usuário, 2026-10-27): como conteúdo, nos 4 tipos de drill, já no MVP, sem módulo nem tipo novo. Os itens de pergunta ficam nas lições por tema, marcados pelas regras de pergunta da biblioteca, como os 9 itens de sim/não da lição 1. Quantos itens de pergunta cada lição terá se decide com o mínimo de material por tema ([07](07-pontos-em-aberto.md), item 30).

| Formato | Tipo de drill | Como funciona |
|---|---|---|
| Transformação | Transformação | Uma afirmação vira pergunta de sim/não, pergunta com *wh-*, pergunta indireta ou *tag question* |
| Pergunta reversa | Transformação | O app dá a resposta e a palavra interrogativa, e você cria a pergunta: *"I've lived here since 2015."* + (how long) → *How long have you lived here?* Sem a palavra na pista, várias perguntas seriam certas, e a transformação marca como errado o que está fora da lista; por isso esse caso fica de fora. |
| Pergunta por pista | PT → EN | O app diz em português o que perguntar: "Pergunte há quanto tempo ela trabalha lá." → *How long has she been working there?* |
| Esclarecimento | Frase-ponte | *Could you repeat that? What do you mean by…? Sorry, did you say X or Y?* |
| Inversão de papéis | Conversa (Fase 4) | Você entrevista a IA, incluindo a parte das perguntas para a empresa no fim da entrevista. Precisa do LLM, assim como a lacuna de informação e o diagnóstico por estágio propostos no [09](09-revisao-critica-2026-10-24.md). |

O conjunto de referência v0.2 já mede o corretor em perguntas: 27 itens no tema `questions` e 60 com a etiqueta `question`.

## Fala conectada *(ideia do usuário, avançado)*

Decidido pelo usuário em 2026-10-30 ([07](07-pontos-em-aberto.md), item 60).

- **O que é:** as formas em que nativos comprimem ou juntam palavras. Para eles é natural; para quem aprende, é difícil de reconhecer no começo, mesmo conhecendo cada palavra escrita.
- **Objetivo:** compreender primeiro. Usar na própria fala é opcional.
- **Lugar no estudo:** é conteúdo avançado. O foco inicial é falar o básico rapidamente e sem tradução mental.
- **Forma:** conteúdo específico, que pode ter seção própria no app, com texto, áudio e exemplos. As 12 fichas de reduções são o ponto de partida.
- **Proposta do Claude, a detalhar:** novas fichas, áudio real onde houver e um exercício de ouvir a forma comprimida e dizer o que foi dito.

## Dicionário *(ideia do usuário, Fase 2)*

Decidido pelo usuário em 2026-10-27 ([07](07-pontos-em-aberto.md), item 55). Expressões comuns e *phrasal verbs* vêm sempre com texto, áudio e exemplos (usuário, 2026-10-30).

- **Palavras, *phrasal verbs* e expressões juntos:** uma busca só e um formato de verbete, que mostra o tipo. O Wiktionary já traz os *phrasal verbs* como verbetes próprios (*give up*, *look forward to*).
- **Cada verbete tem:** os sentidos (em inglês), o IPA americano e o britânico, o áudio e os exemplos.
- **Áudio:** primeiro o real, gravado por pessoas, do Wiktionary, com o sotaque marcado (EUA, Reino Unido e outros, quando houver). Na falta dele, o Kokoro em US e UK, marcado como voz sintética.
- **IPA dos *phrasal verbs*:** o Wiktionary quase nunca traz. O app mostra o IPA de cada palavra (CMUdict, ipa-dict, Britfone) e avisa que a tonicidade da expressão (*give UP*) não aparece; ela não é inventada.
- **Exemplos:** os curtos do Wiktionary e frases do Tatoeba que contêm a palavra ou a expressão. As do Tatoeba já trazem tradução humana para o português e, às vezes, áudio nativo; os outros exemplos têm áudio do Kokoro. As citações antigas e literárias ficam de fora (inglês moderno). A tradução aparece pelo botão PT.
- **Quando não acha:** botões que abrem a busca no navegador, no Google, no Cambridge, no Wiktionary e no YouGlish. O app não chama o Google por API. Só a palavra digitada sai, nunca a voz (regra 1). Com o "YouGlish local", o app também busca a expressão nos podcasts baixados.
- **É consulta, não material de drill:** o verbete mostra a fonte de cada parte (Wiktionary, Tatoeba, Kokoro) e não passa pelas etapas de qualidade item a item, o que seria inviável num dicionário inteiro. Um exemplo que entrar num drill passa pela revisão normal.
- **Ponto de entrada:** tocar numa palavra do feedback ou dos bons exemplos abre o verbete, como o link da contração; também há uma tela de busca.
- **Fontes já baixadas:** o kaikki (extração do Wiktionary, CC BY-SA; o áudio tem licença por arquivo), o CMUdict, o ipa-dict, o Britfone e o Tatoeba ([06](06-fontes-de-conteudo.md)).

## Idioma e sotaque

- Interface só em inglês. Cada mensagem e cada explicação tem um botão **"PT"**, e o uso desse botão vira métrica.
- **De onde vem o português** (decisão do usuário, 2026-10-27):
  - mensagens fixas da tela: traduzidas uma vez pelo Claude, com as etapas de qualidade;
  - regras e avisos das fichas de contrações: a tradução revisada que já existe (`rule_pt`, `warnings_pt`); na dica, que só existe em inglês, o botão mostra a regra completa em português;
  - falas da conversa (Fase 4): o LLM local traduz, marcado como provisório.
  - As frases de estudo (pistas em inglês, respostas, bons exemplos) ficam só em inglês. Se fizer falta, a tradução de uma delas entra depois como conteúdo revisado.
  - Assim, o MVP não usa LLM; ele entra com a conversa.
- Sotaque americano por padrão e britânico como opção: vozes Kokoro US/UK (ver [áudio modelo](#drills)), com a pronúncia comparada ao padrão americano ou britânico.

## Estatísticas (sempre gravadas)

Cada tentativa registra, desde o primeiro dia (decisão do usuário, 2026-10-27). O áudio enviado fica guardado, então tudo o que sai dele pode ser recalculado depois; o que acontece na tela não volta, e por isso é gravado desde o início.

- **Contexto:** data, tipo de drill e item, as versões do conteúdo e do modelo de transcrição, e os limites de medida em vigor (pausa e flag). As listas crescem com as respostas aprovadas, e os limites podem mudar; a versão e os limites dizem como a tentativa foi julgada e medida.
- **Resultado:** certo, errado ou não reconhecido; a regra fixa que disparou, que dá o tipo de erro; os pontos; quantas tentativas até acertar; a autocorreção.
- **Apoio usado:** dica mostrada, bons exemplos vistos, ficha aberta, botão PT e pedidos de repetição. Por item, a contagem de descartes. O que se abre na barra lateral não conta (usuário, 2026-10-30).
- **Transcrições:** a de exibição e a de "prova".
- **Fluência:** tempo até a primeira palavra, pausas, palavras por minuto e trechos sem pausa, como indícios e não como verdade (decisão do usuário, 2026-10-27):
  - são medidos na análise do áudio enviado, nunca pelo toque no botão;
  - o tempo antes de começar a gravar não é medido, porque pensar antes de responder é natural;
  - dentro da resposta também se pode pensar um pouco. Uma pausa que pode ser falta de habilidade no inglês, ou só você pensando com calma, vira uma flag para você revisar;
  - **pausa** é um silêncio de 250 ms ou mais entre duas palavras. É o limite em que a contagem de pausas mais se relaciona com a proficiência; acima de 300 ms, a relação cai ([De Jong & Bosker 2013](https://www.mpi.nl/publications/item1900232/choosing-threshold-silent-pauses-measure-second-language-fluency), com falantes de holandês como L2). Hesitações (*uh*, *um*) são contadas à parte;
  - **duas medidas de pausa:** pausas por minuto e duração média. No mesmo estudo, a contagem acompanha a proficiência, e a duração acompanha a fluência percebida por ouvintes;
  - só contam as pausas entre a primeira e a última palavra, como no estudo, que usou só as pausas dentro de cada enunciado. O que mais distingue o aprendiz do nativo é parar no meio da oração, e não entre orações ([Tavakoli 2011](https://centaur.reading.ac.uk/31323)). O silêncio entre o toque e a primeira palavra é outra medida: o tempo até a primeira palavra;
  - **flag:** uma pausa de 1 s ou mais entre a primeira e a última palavra, ou do toque até a primeira palavra. O 1 s é estimativa do Claude, a ajustar com as primeiras semanas;
  - **revisão da flag:** opcional, na tela "Hoje". Você ouve o trecho em volta da pausa e marca "pensando com calma", "dificuldade com o inglês" ou "outro" (ruído, interrupção). A flag não revisada continua como indício;
  - **efeito:** só indício. A flag não muda a pontuação nem a repetição espaçada, e aparece nas visões por item e por semana;
  - **limites configuráveis:** os 250 ms e o 1 s ficam na configuração do app e podem mudar com o tempo. Cada medida guarda os limites com que foi feita, para que o histórico mostre com quais valores cada período foi medido.
- **Pronúncia:** nota por som, na Fase 2, com o serviço de fonemas.
- **Áudio enviado:** fica guardado só no servidor local.

**Por dia:** o tempo praticado, somando todas as entradas no app, comparado com a meta de até 3h. É uma métrica fundamental (decisão do usuário, 2026-10-27; [07](07-pontos-em-aberto.md), item 3). O tempo conta por atividade nas telas de prática, e não pelo app aberto; a forma exata de medir na interface será discutida na implementação.

Visões (decisão do usuário, 2026-10-27):

| Visão | O que mostra | Quando |
|---|---|---|
| Hoje | O tempo praticado hoje e a meta, itens que vencem e já feitos, a média do dia, o que volta amanhã e as flags a revisar. É a tela de entrada do estudo. | MVP |
| Por item | A mesma conversa feita 20 vezes vira uma curva de evolução: a pontuação do dia ao longo das datas, o intervalo atual e os indícios (tempo até a primeira palavra, pausas, descartes), com os pontos que não melhoram em destaque | MVP |
| Semana | A régua de evolução: tempo praticado por dia, média da semana, itens praticados, regras que mais dispararam (os tipos de erro), itens que mais voltaram (o difícil) e itens que se afastaram rápido (o aprendido rápido) | MVP |
| Alvos da semana | O progresso nos alvos escolhidos na auditoria semanal | Quando a auditoria semanal entrar |
| Prioridades | O que mais se repete e o que estagnou | Quando houver semanas de dados |

## Conteúdo

- Fontes reais primeiro. Uma frase gerada por IA leva a marca `ai_generated` e só é usada quando não houver frase real.
- **Todo item tem um nível CEFR** (A1–C2). Hoje ele é estimado pela palavra mais difícil, pelas listas por nível; a gramática ainda não entra na conta. O app escolhe o conteúdo pelo nível atual (80%) e pelo seguinte (20%). O nível atual é o nível de fala medido pelo app e começa em A1–A2 ([07](07-pontos-em-aberto.md), item 38).
- **O material é organizado por situações e temas do dia a dia**, não por ponto de gramática. Cada item é marcado, por baixo, com as regras que exercita (`rule_ids`). Essa marcação serve para o diagnóstico ("muitos erros de conjugação") e para escolher o reforço: mais material do dia a dia que exercita o ponto fraco.
- **O volume cresce pela necessidade.**
  1. Começa com uma amostra pequena, para validar o formato.
  2. Depois cresce em amplitude (novas situações) e em profundidade onde o feedback mostra fraqueza.
  3. O mínimo por tema, antes de entrar no treino, vamos definir juntos.
- **Padrão de qualidade:** o material escrito ou selecionado pelo Claude precisa estar 100% correto ([CLAUDE.md](../CLAUDE.md)).
- **Formatura:** quando a conversa com a IA atingir o nível excelente (meta C1–C2), o app sugere passar a conversar com nativos, fora do projeto.
- Nada entra nos drills sem o status "revisado".
- **O repositório é a fonte da verdade do material** (decisão do usuário, 2026-10-27): itens, regras, fichas de contrações e listas. Eles são criados e alterados no repositório, em par, com as etapas de qualidade e um commit. Um comando gera o **pacote de conteúdo** (os arquivos que o app e o `Judge` usam, com um manifesto de versão e checksums); o app o carrega no SQLite, e o `Judge` lê o mesmo pacote. O app não edita material.
- **O histórico de aprendizagem fica no banco do app:** tentativas, pontos, repetição espaçada, flags, estatísticas e descartes. O backup guarda o banco, as gravações e os dados processados ([07](07-pontos-em-aberto.md), item 37).

**Regras da carga do pacote** (decisão do usuário, 2026-10-27):

| # | Regra | Por quê |
|---|---|---|
| 1 | O pacote só leva material `reviewed`. Com qualquer item em `draft`, a carga recusa o pacote inteiro e diz qual é o item. | Falhar alto é mais seguro do que pular em silêncio |
| 2 | Carregar o mesmo pacote duas vezes não muda nada | Dá para carregar de novo sem medo |
| 3 | Um ID nunca é reaproveitado | O histórico de um ID sempre fala do mesmo exercício |
| 4 | Nenhum item é apagado. O item que sai do pacote fica aposentado: some dos drills, mas as tentativas antigas continuam apontando para ele. | O histórico não perde nada |
| 5 | Mudança de forma (formas aceitas, moldes, listas, exemplos, pontuação da pista): mesmo ID, versão nova, e o histórico e a repetição espaçada continuam. Mudança no sentido da pista ou no tipo: ID novo, e o antigo é aposentado. Quem decide se é forma ou sentido é o par, ao alterar o material. | O histórico antigo não descreve um exercício diferente |
| 6 | O manifesto traz a versão do conteúdo, com data e sequência (`2026.10.27-1`), e o commit do git. Cada carga registra a versão. | É a versão que cada tentativa grava |
| 7 | O app confere os checksums do manifesto antes de carregar | Pacote corrompido ou editado à mão é recusado |
| 8 | O `Judge` informa em cada resposta a versão que carregou e o `content_sha256` dela. Se um dos dois for diferente do que o app carregou, o app não julga e avisa (o `content_sha256`: usuário, 2026-11-03). | Nunca se julga com as listas de outro pacote, nem com outro conteúdo sob o mesmo número de versão |
| 9 | O áudio modelo só é gerado para texto novo ou alterado, pela combinação de texto e voz | Não refaz todo o áudio a cada carga |
- Os formatos dos arquivos do material ficam no `data/README.md`, escrito na reorganização das pastas ([08](08-construcao-do-app.md#estrutura-do-repositório)).
- Cada item guarda sua fonte e sua licença.

## Dados

- Backup e restauração: fáceis, já no MVP, num dispositivo local e nunca na nuvem ([05](05-arquitetura.md#dados-e-backup); [07](07-pontos-em-aberto.md), itens 2 e 37).
- O áudio fica só no servidor local, com retenção configurável. O padrão é guardar tudo, menos a gravação descartada antes do envio, que é apagada na hora.

## Dispositivos

O navegador é o Google Chrome atual, no PC e no celular (decisão do usuário, 2026-10-27). O MVP roda no PC e no Poco ([01](01-perfil-e-objetivos.md#dispositivos)).

| Dispositivo | Papel | Quando |
|---|---|---|
| PC (Morefine S500+, com headset) | Prática principal | MVP |
| Poco X7 Pro | Prática fragmentada e gravador | MVP |
| Gravador digital | Gravações recebidas depois, pela pasta de entrada | Fase 3 |

O microfone só funciona em página com HTTPS, então o PC e o Poco precisam da CA do HTTPS local instalada ([05](05-arquitetura.md#componentes)).
