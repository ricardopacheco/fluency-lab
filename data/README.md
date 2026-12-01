# Dados do projeto (`data/`)

Tudo nesta pasta é commitado. Os downloads ficam em `tmp/downloads/` (fora do git, baixados de novo pelo manifesto), e os dados privados, em `storage/`. Os caminhos usados pelo código estão em [`python/fluency/paths.py`](../python/fluency/paths.py). A variável `FLUENCY_DATA` troca esta pasta por um [pacote de conteúdo](#tmppacks-o-pacote-de-conteúdo), com a mesma estrutura.

## Pastas

| Pasta | O que é |
|---|---|
| `content/` | O material de estudo: a lição 1, as regras, as regras fixas, as listas dos moldes e as fichas de contrações |
| `golden-set/` | O conjunto de referência, que mede os corretores. Tem o [próprio README](golden-set/README.md). |
| `contracts/` | Os contratos em JSON compartilhados com o Elixir: o [retrato do julgamento](#contractsjudgesnapshotjsonl-o-retrato-do-julgamento), o [contrato do serviço de julgamento](#contractsjudgev1json-o-contrato-do-serviço) e o [da transcrição](#contractsspeechv1json-o-contrato-da-transcrição), com as fixtures de áudio sintético. |
| `pipeline/` | As fontes de download, os catálogos de episódios e o manifesto dos downloads |
| `reminders/` | Os lembretes provisórios, em `.ics` |
| `cmudict/` | O dicionário de pronúncia CMUdict (licença BSD), usado pela regra fixa do *a/an* |

## O material

- **O repositório é a fonte da verdade do material:** itens, regras, fichas e listas são criados e alterados aqui, em par, com um commit ([03](../docs/03-requisitos-do-app.md#conteúdo); [07](../docs/07-pontos-em-aberto.md), item 53).
- **Nada entra nos drills sem o status `reviewed`.** Antes disso, todo conteúdo novo passa pelas etapas de qualidade do [CLAUDE.md](../CLAUDE.md#qualidade).
- **O app e o `Judge` leem o [pacote de conteúdo](#tmppacks-o-pacote-de-conteúdo)**, gerado daqui. As regras da carga estão em [03, "Conteúdo"](../docs/03-requisitos-do-app.md#conteúdo).
- **Arquivos gerados e registros:** os `REVIEW.md` e o `linters/EVAL.md` são gerados pelos scripts e não se editam à mão. Os `verification-*.md` e os `changes-*.json` são registros históricos e não se editam ([CLAUDE.md](../CLAUDE.md#acordo-de-trabalho-em-par)).

## `content/packs/week-01/`: a lição 1

### `items.jsonl`

Os 100 itens da lição, um por linha. **É gerado por `python/fluency/content/build_week01.py` e não se edita à mão:** mude o `handwritten.json` ou o `registers.json` e rode o build. O build também lê os downloads do tier 1 (frases do Tatoeba e listas por nível).

Campos comuns:

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | `W01-001` a `W01-100`, guardado no `handwritten.json` ([abaixo](#os-ids-dos-itens)). Hoje: `cue_pt` (001–025), `transform` (026–050), `frame` (051–075) e `chunk` (076–100). O arquivo sai em ordem de ID. |
| `type` | sim | `cue_pt` (português → inglês), `transform` (transformação), `frame` (pergunta pessoal) ou `chunk` (frase-ponte) |
| `theme` | sim | Tema do dia a dia. Na lição 1: `routine_home`, `work_interview`, `people_family` ou `food_weather_leisure` |
| `rule_ids` | sim | IDs de `rules.jsonl` que o item exercita. O build recusa ID inexistente. Vazio em `chunk`. |
| `cefr` | sim | `A1` a `C2`. Em `cue_pt`, estimado pela palavra mais difícil (listas CEFR-J e Octanove) ou corrigido em `cue_pt_fix`; em `transform`, o nível da frase-base; em `frame` e `chunk`, escrito à mão |
| `prompt` | sim | O que o app mostra. As chaves dependem do tipo (abaixo). |
| `source` | sim | De onde o item veio. As chaves dependem do tipo (abaixo). |
| `ai_generated` | sim | `true` quando o Claude escreveu o item (`frame` e `chunk`) |
| `registers` | sim | Frase → `formal`, `informal` ou `neutral`, para cada frase de `accepted`, `model_answer` e `examples`. Vem do `registers.json`. |
| `notes` | sim | Frase → `en` e `pt`, a nuance das frases que precisam disso. Pode estar vazio. Vem do `registers.json`. |
| `status` | sim | `draft` ou `reviewed`, igual para a lição inteira. Vem do `handwritten.json`; se o build achar qualquer problema, grava `draft`. |

Campos de cada tipo:

| Campo | Obrigatório | O que é |
|---|---|---|
| `prompt.pt` | em `cue_pt` | A frase em português |
| `prompt.from`, `prompt.cue` | em `transform` | A frase de partida e a pista: `(she)`, `(my brother)`, `(they)`, `(negative)`, `(question)` ou `(right now)` |
| `prompt.question` | em `frame` | A pergunta pessoal |
| `prompt.situation_pt` | em `chunk` | A situação, em português |
| `accepted` | em `cue_pt`, `transform` e `chunk` | As respostas aceitas, comparadas depois do normalizador (`python/fluency/judge/normalize.py`). `...`, em qualquer posição, aceita continuação livre, inclusive vazia, e a resposta aceita só assim também vai à revisão diária. |
| `frames` | em `frame` | Os moldes (sintaxe [abaixo](#sintaxe-dos-moldes)) |
| `model_answer` | em `frame` | A resposta modelo |
| `structure` | em `frame` | 1 a 3 estruturas, mostradas depois de uma resposta não reconhecida (sintaxe [abaixo](#a-estrutura-tem-outra-sintaxe)) |
| `examples` | em `frame` | Os bons exemplos. Com o `model_answer`, são os modelos mostrados quando a segunda tentativa também não é reconhecida. |
| `linters_off` | não (só em `frame`) | IDs de regras fixas (`LN-…`) que não valem no item. Hoje só no W01-069. |
| `source.kind` | sim | `tatoeba` (`cue_pt`), `derived` (`transform`) ou `authored` (`frame` e `chunk`) |
| `source.license` | sim | `CC BY 2.0 FR`, a licença do Tatoeba, em `cue_pt` e `transform`; `project-authored`, texto próprio do projeto, sem licença de terceiros, em `frame` e `chunk`. Sem ele, o build grava `draft`. |
| `source.en_ids`, `source.pt_id` | em `cue_pt` | Os IDs das frases no Tatoeba |
| `source.fix` | não (só em `cue_pt`) | A referência da correção, quando a frase tem `cue_pt_fix` |
| `source.base`, `source.base_en_id` | em `transform` | A frase-base e o ID dela no Tatoeba |
| `source.by` | em `frame` e `chunk` | Quem escreveu: `claude` |

A carga do app recusa um campo fora destas duas tabelas, ou de outro tipo (`frames` num `cue_pt`), e o `make_pack` também. No Python, a lista é o `ITEM_FIELDS` do `build_week01.py`.

### `registers.json`

O registro dos bons exemplos ([07](../docs/07-pontos-em-aberto.md), item 56). Tem `note`, `formal`, `informal` e `notes`. `formal` e `informal` ligam a frase, pelo texto exato, à fonte do rótulo; o que não está neles é `neutral`. `notes` liga a frase à nuance, em `en` e `pt`. Ao mudar uma frase no `handwritten.json`, mude também aqui. O build põe a primeira forma neutra no começo de `accepted`, porque a resposta destacada é sempre `neutral`.

### `handwritten.json`

De onde o build monta a lição. Este é o arquivo que se edita, em par.

| Campo | Obrigatório | O que é |
|---|---|---|
| `note` | não | Texto livre. O build não lê. |
| `status` | não (sem ele, `draft`) | `draft` ou `reviewed`, para a lição inteira |
| `status_note` | não | A justificativa do status. O build não lê. |
| `retired_ids` | não | Os IDs aposentados, que nunca voltam ([abaixo](#os-ids-dos-itens)). Cada um: `id` e `reason`. |
| `frames` | sim | As perguntas pessoais (abaixo) |
| `chunks` | sim | As frases-ponte (abaixo) |
| `transform` | sim | A configuração das transformações (abaixo) |
| `cue_pt_keep` | sim | Frases em português já verificadas, que entram antes do sorteio. Assim, uma exclusão não embaralha o tema inteiro. Cada uma: `id`, `pt` e `ref` (de qual verificação veio). |
| `cue_pt_fix` | não | Correções por frase em português (abaixo) |
| `cue_pt_exclude` | não | Frases recusadas na revisão, que nunca entram. Cada uma: `pt` e `reason`. |

Os itens `cue_pt` não estão neste arquivo: o build os monta a partir do Tatoeba (ManyThings), por tema, com as frases de `cue_pt_keep`. Hoje as 25 estão lá. O sorteio, com semente fixa, só preenche um lugar vago, e as regras dele estão no início de `build_week01.py`.

#### Os IDs dos itens

Cada item tem o ID guardado neste arquivo, e não na ordem do build, para respeitar as regras 3 a 5 da carga ([03](../docs/03-requisitos-do-app.md#conteúdo)):

| Tipo | Onde fica o ID |
|---|---|
| `cue_pt` | `cue_pt_keep[].id` |
| `transform` | `transform.bases[].steps`, passo → ID |
| `frame` | `frames[].id` |
| `chunk` | `chunks[].id` |

- **Item novo:** leva o próximo ID livre, nunca um que já existiu.
- **Mudança de forma** (formas aceitas, moldes, listas, exemplos): mesmo ID.
- **Mudança no sentido da pista ou no tipo:** ID novo, e o antigo vai para `retired_ids`. Quem decide se é forma ou sentido é o par, ao alterar o material.
- **Item que sai da lição:** o ID vai para `retired_ids`.
- **Frase sorteada:** ainda não tem ID. Depois de verificada, entra em `cue_pt_keep`, com um.

O build para, sem gravar nada, e diz qual é o próximo ID livre quando há item sem ID, ID fora do formato, ID repetido, ID de `retired_ids` de volta na lição ou um ID do `items.jsonl` em disco que sumiu sem entrar em `retired_ids`.

#### Campos de cada parte

Cada pergunta pessoal (`frames[]`):

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | O ID do item |
| `theme`, `rule_ids`, `cefr` | sim | Como em `items.jsonl` |
| `question` | sim | A pergunta. Vira `prompt.question`. |
| `frames` | sim | Os moldes |
| `model_answer` | sim | A resposta modelo. Precisa casar com um molde. |
| `structure` | sim | As estruturas. Preenchida, cada uma precisa casar com um molde. |
| `examples` | sim | Os bons exemplos. Cada um precisa casar com um molde. |
| `linters_off` | não | Regras fixas desligadas no item |
| `ref` | não | De qual verificação veio o item. O build não lê. |

Com qualquer problema, o build grava a lição como `draft` e lista o problema: item sem `source.license`, regra inexistente em `rule_ids`, regra fixa disparando numa resposta aceita, num bom exemplo ou numa estrutura preenchida (menos as de `linters_off`), bom exemplo e estrutura que nenhum molde aceita, ou, no `registers.json`, frase fora da lição, frase nos dois registros, rótulo sem fonte, nota sem `en` ou `pt`, seção desconhecida, resposta modelo que não é `neutral` e item sem forma aceita `neutral`.

Cada frase-ponte (`chunks[]`): `id`, `theme`, `cefr`, `situation_pt` e `accepted`, todos obrigatórios. O build grava `rule_ids` vazio.

As transformações (`transform`):

| Campo | Obrigatório | O que é |
|---|---|---|
| `ing` | sim | Verbo → forma com -ing (`work` → `working`). Só estes verbos podem aparecer numa frase-base. |
| `subjects` | sim | As pistas de sujeito: `cue` (`(she)`, `(my brother)`, `(they)`), `subject`, `third` (`true` quando o verbo leva -s) e as trocas de *my*, *me* e *myself* (`poss`, `obj`, `refl`) |
| `bases` | sim | As frases-base (abaixo) |

Cada frase-base (`bases[]`):

| Campo | Obrigatório | O que é |
|---|---|---|
| `en_id` | sim | O ID da frase no Tatoeba. O build confere se o texto é o mesmo. |
| `en` | sim | A frase, no formato *I* + verbo + resto (*I work at home.*). Verbo com passado igual à base (*read*, *put*) é recusado. |
| `theme` | sim | O tema |
| `steps` | sim | Passo → ID do item: os passos que viram itens, na ordem (tabela abaixo). `{"she": "W01-026", "neg": "W01-027"}` |
| `extra` | não | Formas aceitas a mais, revisadas a dedo, por passo: `{"they": ["They like their jobs very much."]}` |
| `continuous` | não | Informativo; o build não lê. Nas 5 bases, `true` coincide com o passo `now`. |

| Passo | Parte de | Pista | Resposta | Regras |
|---|---|---|---|---|
| `she` | a base | `(she)` | *She works at home.* | R-PS-3S (e R-PRON-HIS-HER quando troca *my*) |
| `neg` | a resposta do `she` | `(negative)` | *She doesn't work at home.* | R-PS-NEG |
| `q` | a resposta do `neg` | `(question)` | *Does she work at home?* | R-PS-Q |
| `bro` | a base | `(my brother)` | *My brother works at home.* | R-PS-3S (e R-PRON-HIS-HER quando troca *my*) |
| `they` | a base | `(they)` | *They work at home.* | R-PS-3S |
| `now` | a base | `(right now)` | *I'm working at home right now.*, e também *Right now I'm working at home.* | R-PC-NOW |

Cada correção (`cue_pt_fix[]`):

| Campo | Obrigatório | O que é |
|---|---|---|
| `pt` | sim | A frase em português, igual à do Tatoeba. Precisa estar na lição; senão, o build grava `draft`. |
| `add` | não | Respostas aceitas a mais. Uma forma que o normalizador já iguala a outra (*We're* = *We are*) não entra duas vezes. |
| `remove` | não | Respostas do Tatoeba que saem. Se uma não existir, o build para. |
| `cefr` | não | Nível corrigido, aplicado antes do sorteio |
| `ref` | sim | De qual verificação veio a correção. Vira `source.fix`. |

### `frame-battery*.jsonl`: as baterias de respostas

Respostas escritas para medir os moldes das perguntas pessoais, uma por linha. O `fluency.content.eval_frames` as julga com o mesmo código do app e compara com o esperado.

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | O item `frame` (`W01-051` a `W01-075`) |
| `answer` | sim | A resposta |
| `expected` | sim | `correct` ou `wrong` |
| `note` | sim | O motivo do erro, em inglês, com a regra (*missing article before a job noun (R-ART-JOB)*). Nas certas, em geral vazio. |

| Arquivo | Respostas | Papel |
|---|---|---|
| `frame-battery.jsonl` | 612 (400 certas, 212 erradas) | Regressão. Foi escrita por quem conhecia os moldes. |
| `frame-battery-blind.jsonl` | 602 (402 certas, 200 erradas) | Regressão. Foi cega, mas já orientou ajustes nos moldes. |
| `frame-battery-blind-2.jsonl` | 600 (400 certas, 200 erradas) | A medida que vale (ver [10](../docs/10-andamento.md)) |

## `content/rules/rules.jsonl`: a biblioteca de regras

Uma regra por linha. O validador, a carga do app e o `make_pack` recusam campo desconhecido: um campo novo entra primeiro no app e em `REQUIRED` ou `OPTIONAL` do `validate_rules.py`.

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | `R-…` (`grammar`, `variety` e parte de `lexical`), `L-…` (`lexical`) ou `P-…` (`pronunciation`). O validador confere o prefixo. |
| `category` | sim | `grammar`, `variety`, `lexical` ou `pronunciation` |
| `title` | sim | Título curto, em inglês |
| `cefr` | sim | `A1` a `C2` |
| `week` | não | Número inteiro: a semana da "ênfase sugerida na linha do tempo" ([02](../docs/02-plano-de-estudos.md#ênfase-sugerida-na-linha-do-tempo-primeiras-8-semanas)). Fica de fora quando a regra não tem semana, como as do segundo ciclo. |
| `rule_en` | sim | A regra curta, em inglês |
| `rule_pt` | sim | A tradução revisada, mostrada pelo botão PT |
| `reminder` | sim | O lembrete breve: só o contraste (*he/she/it → verb + s*) |
| `examples` | sim | Frases certas, pelo menos uma |
| `wrong` | sim | Pares `{"wrong", "right"}` de erro típico. Pode ser uma lista vazia. |
| `status` | sim | `draft` ou `reviewed` |
| `sources` | sim em `reviewed` | As URLs que sustentam a regra |
| `notes` | não | Observação |

Em `rules/verification/` ficam os relatórios das verificações (`batch-*.md`, `second-pass.md`) e os arquivos de mudanças (`changes-*.json`), que o `fluency.content.apply_rule_changes` aplicou. O formato desses arquivos está no início do script.

## `content/linters/`: as regras fixas

### `linters.json`

Tem um `note`, que explica a semântica, e a lista `linters`, com as 92 regras fixas.

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | `LN-…`. É o ID que o `linters_off` usa. |
| `rule_id` | sim | A regra de `rules.jsonl` que o feedback cita |
| `type` | sim | O tipo de erro, da taxonomia do conjunto de referência (`golden-set/taxonomy.json`, `error_types`). O `eval_linters` recusa tipo fora dela e compara com o gabarito. A `LN-SHORT-ANS-CONTRACTION` (*Yes, I'm.*) usa `auxiliary`, o mais próximo da taxonomia, embora a descrição dele fale de auxiliar faltando ou errado (usuário, 2026-10-31). |
| `pattern` | sim, menos com `special` | Regex sobre a frase em minúsculas e com apóstrofos normalizados. `{NOME}` vira a lista de mesmo nome do `lexicon.json`. |
| `unless` | não | Lista de regex. Se uma casar em qualquer ponto da frase, a regra não dispara. |
| `unless_before` | não | Lista de regex aplicada aos 40 caracteres antes do trecho encontrado. Cada uma termina em `$`. |
| `special` | não | Lógica no código, no lugar do `pattern`. Hoje só `a_an` (LN-A-AN), que usa o CMUdict. |
| `tests` | não, mas todas têm | `{"hit": [...], "miss": [...]}`: frases em que a regra deve e não deve disparar. O `eval_linters` roda esses testes. |

### `lexicon.json`

| Campo | Obrigatório | O que é |
|---|---|---|
| `note` | não | Texto livre |
| `lists` | sim | Nome em maiúsculas → lista de fragmentos de regex (`SUBJ`, `AUX`, `WH`…). No padrão, `{NOME}` vira as alternativas, das mais longas para as mais curtas. |
| `verbs` | sim | Um verbo por entrada: `base\|3ª pessoa\|passado\|particípio` (`work\|works\|worked\|worked`). Geram as listas `VERB_BASE`, `VERB_BASE_UNAMBIG` (passado diferente da base), `VERB_3S`, `VERB_PAST`, `VERB_PP` e `VERB_PAST_ONLY`. O build da lição também usa estes verbos. |
| `past_only_exclude` | não | Passados que ficam fora de `VERB_PAST_ONLY` (hoje *got* e *showed*) |

## `content/frames/slots.json`: as listas dos moldes

| Campo | Obrigatório | O que é |
|---|---|---|
| `note` | não | Texto livre |
| `slots` | sim | Nome em maiúsculas → lista de fragmentos de regex, já normalizados (minúsculas, sem pontuação, contrações expandidas). Uma entrada pode usar `{NOME}` de outra lista ou de um padrão do código; uma referência circular é erro. Onde a combinação livre gera erro (*a bread*, *two friend*), a entrada guarda a frase inteira. |

As listas crescem com as respostas reais, depois das etapas de qualidade ([03](../docs/03-requisitos-do-app.md#respostas-pessoais-moldes)).

Algumas lacunas não estão no arquivo: são padrões em `python/fluency/judge/frames.py` (`PATTERNS`).

| Lacuna | Tipo | O que aceita |
|---|---|---|
| `TIME`, `DAY`, `NUMBER`, `N2`, `YEAR` | fechada | Hora, dia da semana, número, número de 2 a 99 e ano de 1900 a 2099 |
| `JOB`, `THING`, `ORG_NAME`, `PLACE_NAME` | aberta (`OPEN_PATTERNS`) | Profissão, tarefa ou coisa, nome de empresa e nome de lugar, em texto livre, com algumas recusas |

Uma resposta aceita só por causa de uma lacuna aberta também vai para a revisão diária (`via_open_slot()`; [03](../docs/03-requisitos-do-app.md#respostas-pessoais-moldes)). Quatro listas também servem de recusa: `ORG_NAME` não aceita o que está em `WORKPLACE` e `INSTITUTION` (*I work at bank*), e `PLACE_NAME` não aceita o que está em `THE_PLACE` e `NO_PLACE` (*He lives in USA*).

## `content/contractions/contractions.json`: as fichas de contrações

No topo:

| Campo | Obrigatório | O que é |
|---|---|---|
| `note` | não | Texto livre |
| `key_pt` | sim | A chave de leitura das aproximações, em português. O `REVIEW.md` mostra esta. |
| `key_en` | não | A mesma chave em inglês, com os mesmos itens. O código não lê. |
| `items` | sim | As 70 fichas (abaixo) |

Cada ficha (o validador, a carga do app e o `make_pack` recusam campo desconhecido: um campo novo entra primeiro no app e em `REQUIRED` ou `OPTIONAL` do `validate_contractions.py`):

| Campo | Obrigatório | O que é |
|---|---|---|
| `contraction` | sim | A contração ou redução (*I'm*, *gonna*). Não pode repetir. |
| `group` | sim | `be`, `have`, `will`, `would_had`, `negative`, `modal_have`, `let` ou `reduction` |
| `register` | sim | `standard`, `informal` ou `nonstandard` |
| `written` | não | `false` quando a forma não se escreve (hoje só *hafta*). Aí os exemplos não precisam trazer a contração. |
| `full` | sim | As formas cheias. Todas, quando há ambiguidade (*I'd* = *I would*, *I had*). |
| `ipa_us`, `ipa_uk` | sim | IPA no estilo dos dicionários, entre barras (`/aɪm/`). O validador compara o americano com o `ipa_dict` baixado; uma diferença vira nota, não erro. |
| `sounds_like` | sim | A aproximação para quem fala português, pela pronúncia americana (*Áim*). Começa com maiúscula e usa só as letras da chave. |
| `sounds_like_uk` | não | A aproximação britânica, só quando ela muda muito |
| `warnings_en`, `warnings_pt` | sim | Os avisos onde a aproximação engana, em inglês e em português, em igual número |
| `examples` | sim | Frases com a contração. Numa ficha `standard`, nenhuma regra fixa pode disparar. |
| `wrong` | não | Pares `{"wrong", "right"}` de erro típico. Nenhuma regra fixa pode disparar na forma certa. |
| `rule_ids` | não | IDs de `rules.jsonl` |
| `audio` | não | O lugar do áudio da ficha. Hoje é `null` em todas, e o formato do valor ainda não foi definido. Até lá, a carga do app e o `make_pack` recusam um valor preenchido. |
| `status` | sim | `draft` ou `reviewed` |

## Sintaxe dos moldes

Definida no início de `python/fluency/judge/frames.py`:

| Sintaxe | O que é |
|---|---|
| `(a\|b)` | Alternativas. Podem ficar uma dentro da outra. |
| `[x]` | Trecho opcional |
| `{SLOT}` | Lacuna: um padrão do código ou uma lista de `slots.json` |

Exemplo: `I [usually] (wake|get) up at {TIME}.` aceita *I usually wake up at 7 a.m.* e *I get up at seven.*, e recusa *I wakes up at seven.*

- A comparação é feita depois do normalizador, na resposta e no molde: minúsculas, sem pontuação, contrações sem ambiguidade expandidas. Por isso, *I'm* no molde aceita *I am* na resposta.
- Os espaços em volta de `[` e `(` não mudam nada: cada palavra leva o próprio espaço. Por isso, `[s]` colado numa palavra não é um sufixo opcional (`dog[s]` aceita *dog s*); escreva `(dog|dogs)`.
- As regras fixas rodam antes dos moldes ([03](../docs/03-requisitos-do-app.md#respostas-pessoais-moldes)).

### A estrutura tem outra sintaxe

No campo `structure`, o que o usuário vê é diferente:

- `[job]` é uma lacuna para preencher, e não um trecho opcional;
- `a/an` e `He's/She's` são alternativas, separadas por `/`;
- ` / `, com espaços, separa duas estruturas inteiras (*Yes, I like it. / Yes, I love it.*).

Para conferir, o build preenche cada lacuna com um valor típico (`STRUCTURE_FILL`, em `build_week01.py`). Uma lacuna nova precisa de um valor ali.

## `pipeline/`: fontes, catálogos e manifesto

### `sources.json`

As fontes baixadas pelo `fluency.pipeline.fetch`. Tem um `note`, a lista `sources` e a lista `manual`.

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | O nome da fonte. Vira a pasta em `tmp/downloads/tier<N>/<id>/`. |
| `tier` | sim | O bloco de download. O tier 1 tem os dados básicos, necessários para montar a lição e validar as fichas. |
| `license` | sim | A licença, registrada mesmo para uso pessoal |
| `method` | sim | `http` (arquivos) ou `git` (clone raso) |
| `base`, `files` | em `http` | O endereço-base e os arquivos. Cada arquivo é um caminho ou `{"path", "save_as"}`, quando o nome salvo muda. |
| `mirrors` | não (só em `http`) | Endereços-base alternativos, tentados em ordem |
| `url` | em `git` | O repositório |
| `notes` | não | Observação |

Cada item de `manual` (`id`, `reason`, `url`) é uma fonte que precisa de download à mão. O `--list` mostra essas fontes.

### `feeds.json`

As fontes de áudio com transcrição, baixadas em partes pelo `fluency.pipeline.catalog`.

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | O nome da fonte. Dá nome ao catálogo e à pasta `tmp/downloads/feeds/<id>/`. |
| `name` | sim | O nome legível |
| `rss` | sim, menos em `voa_zone` | O feed |
| `type`, `zone` | só na VOA | `voa_zone` e a seção de artigos do site, lida no lugar do feed |
| `max_pages` | não (só em `voa_zone`) | Limite de páginas lidas da seção. Sem ele, 1000. Hoje nenhuma fonte usa. |
| `transcript` | sim | Como achar a transcrição: `bbc_6min_page`, `ted_page`, `item_link`, `changelog_repo`, `podcast_tag`, `npr_transcript`, `site_page` ou `quanta_tag` |
| `show_dir` | em `changelog_repo` | A pasta do programa no repositório de transcrições do Changelog (tier 1) |
| `site` | em `site_page` | O site onde ficam as páginas dos episódios |
| `posts_api` | em `quanta_tag` | A API de posts da Quanta |
| `audio_host` | não | Baixa o áudio direto desse host, sem os redirecionamentos de rastreio |
| `license` | sim | A licença |
| `caveat` | não | Um aviso sobre a fonte |

### `manifest.lock.json`

O registro de tudo o que foi baixado, para conferir os arquivos ou baixar tudo de novo. É gravado pelo `fetch` e pelo `catalog fetch`. Cada chave é um caminho relativo a `tmp/downloads/`.

**O manifesto só muda quando o que foi baixado muda:**
- **Download igual ao registrado:** a entrada fica como está, com o `fetched_at` antigo. Depois de baixar tudo numa máquina nova, um `git diff` vazio mostra que cada arquivo chegou inteiro e idêntico.
- **Download diferente:** o comando avisa no log (`AVISO: <chave> mudou: ...`) e grava a entrada nova. A árvore do git fica suja, e o `make_pack` recusa até a decisão.
- **A decisão, em par** (usuário, 2026-12-01):
  1. baixar o arquivo de novo. Se o `sha256` se repete, é conteúdo novo; se muda outra vez, era um download corrompido;
  2. se é conteúdo novo, rodar as validações: o passo 4 do "Desenvolvimento" do [README](../README.md#desenvolvimento) e a varredura completa do Tatoeba (`eval_linters --scan 3000000 --report data/content/linters/EVAL.md`);
  3. com as validações passando, fazer o commit do manifesto, junto do `EVAL.md` quando ele mudar.
- **O que muda sozinho na origem:** as exportações do Tatoeba, que têm sempre o mesmo endereço, e as fontes `git`, baixadas no commit mais recente.

| Entrada | Chave | Campos |
|---|---|---|
| Arquivo (`http`) | `tier<N>/<fonte>/<arquivo>` | `source`, `url` (o endereço usado, que pode ser um espelho), `license`, `size` (bytes), `sha256` e `fetched_at` (UTC, de quando este conteúdo foi baixado pela primeira vez) |
| Repositório (`git`) | `tier<N>/<fonte>` | `source`, `url`, `license`, `commit` e `fetched_at` |
| Episódio | `feeds/<fonte>/<item>/audio.mp3` | `source`, `url`, `license`, `size`, `sha256` e `transcript` (o endereço da transcrição usada) |

Só o áudio do episódio tem checksum. A transcrição fica ao lado, em `transcript.html` (ou `transcript.txt`, quando a fonte usa `podcast_tag`); no Changelog, ela vem do repositório de transcrições.

### `catalog/<id>.jsonl` e `catalog/<id>.md`

A lista de episódios de cada fonte de `feeds.json`. **O `.md` é a vista editável e manda nas marcações:** marque `- [x]` no que quer baixar. Os dois arquivos são reescritos pelo `catalog refresh`, `select` e `fetch`.

Cada linha do `.jsonl`:

| Campo | Obrigatório | O que é |
|---|---|---|
| `id` | sim | O ID do episódio: o número nas fontes do Changelog (com o programa na frente quando o episódio é de outro programa do feed), o número do artigo na VOA, `ep-AAMMDD` na BBC e, nas outras fontes, `AAAAMMDD-` mais 8 caracteres de hash |
| `date` | sim | `AAAA-MM-DD` |
| `title` | sim | O título |
| `page` | sim | A página do episódio, como vem no feed |
| `audio` | sim | O endereço do áudio. Na VOA, fica `null` até o download. |
| `audio_bytes` | sim | O tamanho informado pelo feed (0 quando não informa). É atualizado no download. |
| `transcript` | sim | O endereço da transcrição, `repo:<caminho>` no Changelog, ou `null` quando não há. O `refresh` desmarca episódio sem transcrição. |
| `selected` | sim | A marcação, copiada do `.md` |
| `note` | não | O motivo de uma falha no download (`falhou: …`) |

Cada linha do `.md`: ``- [x] `id` data · título · tamanho · com/sem transcrição``, com a nota quando há e ✅ quando o episódio já está no manifesto. O ✅ não olha o disco: numa máquina nova, o `catalog fetch` baixa de novo o episódio marcado que está no manifesto mas sem o `audio.mp3` em `tmp/downloads/`, e o `catalog fetch --dry-run` mostra quantos faltam.

### `candidates-2026-10-25.md`

A pesquisa de podcasts candidatos, verificada em 2026-10-25, com transcrição, licença e motivo de cada escolha ou descarte. Está datada no nome.

## `cmudict/`

O `cmudict.dict` é o dicionário de pronúncia da Carnegie Mellon, com a licença BSD em `LICENSE`. É uma cópia do download `tmp/downloads/tier1/cmudict/` (commit `7479086` no manifesto), commitada porque a regra fixa do *a/an* (LN-A-AN) depende dele.

- Cada linha tem a palavra e os fonemas: `'cause K AH0 Z`. O código usa a primeira pronúncia de cada palavra (ignora as variantes `palavra(2)`) e decide *an* quando o primeiro fonema é vogal.
- **Sem o arquivo, ou com ele vazio, o código para com erro** ao criar o `Linter` (`load_cmudict()` em `python/fluency/judge/lint.py`), para a regra do *a/an* nunca se desligar sem aviso.

## `contracts/judge/snapshot.jsonl`: o retrato do julgamento

O que o normalizador, as regras fixas e os moldes respondem hoje, um caso por linha, para nenhum resultado mudar sem que se perceba. **É gerado pelo `fluency.judge.snapshot` e não se edita à mão:** o `--check` compara, e o `--write` grava de novo depois de uma mudança intencional, que aparece no diff. Só tem texto de `data/`, nunca áudio nem nada de `storage/`, e não entra no pacote.

| `kind` | Um caso para | Campos, além de `text` e `hits` |
|---|---|---|
| `battery` | Cada resposta das baterias | `source`, `id`, `expected`, `normalized`, `result`, `conflict`, `open_slot` |
| `form` | Cada frase de `accepted`, `model_answer` e `examples` | `source`, `id`, `field`, `normalized`; nos itens `frame`, também `result`, `conflict`, `open_slot` |
| `linter_test` | Cada frase de `tests` de `linters.json` | `id`, `expect` (`hit` ou `miss`) |
| `golden` | Cada frase do conjunto de referência (`text` e `accepted`) | `id`, `field`, `normalized` |
| `judge_item` | O que `judge_item()` responde: as baterias nos itens `frame` e, em cada item, as formas aceitas, hesitações, vazio, resposta fora da lista e regra fixa. Vem no fim do arquivo. | `source`, `id`, `type`, `variant`, `result`, `conflict`, `review` |

`hits` é a lista de achados de `Linter.check()`: `linter`, `rule_id`, `type`, `span`, `start` e `end`. `result` é `certo`, `errado` ou `nao_reconhecido`, de `frames.judge()` ou `judge_item()`; `open_slot` diz se a resposta só foi aceita por uma lacuna aberta, e `review` traz os motivos para ir à revisão diária.

## `contracts/judge/v1.json`: o contrato do serviço

O que o serviço de julgamento (`python/fluency/services/judge.py`) recebe e responde, com exemplos de item real da lição 1. O teste do Python (`test_judge_contract.py`) confere cada exemplo contra o serviço de verdade, e o Elixir usa o mesmo arquivo ([08](../docs/08-construcao-do-app.md#serviços-externos-atrás-de-interfaces-behaviours)). Mudança que quebra quem consome vira um `v2.json`.

| Chave | O que é |
|---|---|
| `limits` | Os padrões dos limites do pedido, iguais aos do serviço (`Limits`), e numa nota, como mudá-los. Os exemplos valem com os padrões. |
| `values` | Os valores de `result` e de `review` |
| `volatile` | Os campos que mudam com o pacote e o código (`pack_version`, `content_sha256`, `judge_code_sha256`, `problems`). Nos exemplos são amostras: confira o formato. |
| `fields` | Os campos de cada corpo: pedido, julgamento, achado, erro e estado |
| `states` | Em que estado o serviço está em cada exemplo: `loaded`, `no_pack` ou `current_altered` |
| `examples` | `name`, `state`, `method`, `path`, `request` (ou `raw_body_bytes`), `status` e `response` |

| Rota | Respostas |
|---|---|
| `POST /v1/judge` | 200 com `pack_version`, `content_sha256`, `result`, `hits` e `review`; 404 item desconhecido; 413 corpo acima do limite; 422 pedido inválido (campo a mais, limite, base64), sem devolver a resposta enviada; 503 sem pacote, nunca um julgamento |
| `GET /v1/health` | 200 com `status`, `pack_version`, `content_sha256` e `judge_code_sha256`; 503 sem pacote válido, com `problems` |
| `POST /v1/reload` | Lê o `current` de novo e roda o `verify_pack`, inclusive o código do julgamento. 200 com a versão nova; 409 com `problems`, e o que estava carregado continua |

**De qual pacote saiu a resposta** (regra 8 da carga, [03](../docs/03-requisitos-do-app.md#conteúdo)): toda resposta que traz o `pack_version` traz junto o `content_sha256` do manifesto, inclusive os erros, e os dois são `null` sem pacote. A versão sozinha não basta: um pacote gerado de novo depois de apagar `tmp/packs/`, ou em outra máquina, pode ter o mesmo nome e outro conteúdo. O app compara os dois e, se um deles for diferente, não julga.

**Os motivos de `review`** ([03](../docs/03-requisitos-do-app.md#comparação-das-respostas)):

| Motivo | Quando |
|---|---|
| `conflito` | Uma regra fixa disparou e a lista ou o molde também aceitou. O resultado é `errado`. |
| `lacuna_aberta` | `certo` só por uma lacuna aberta |
| `reticencias` | `certo` só por uma forma com `...` |
| `nao_reconhecido` | Toda tentativa não reconhecida, inclusive a transcrição vazia |

O app acrescenta duas marcas próprias, que o serviço não devolve ([03](../docs/03-requisitos-do-app.md#ouvinte-exigente)). Elas são gravadas junto de `nao_reconhecido`, quando o `Judge` recusa conferir a transcrição:

| Marca | Quando |
|---|---|
| `too_long` | A transcrição passou do limite da resposta (413, ou o 422 `string_too_long` em `answer`) |
| `not_speech` | A transcrição tem uma "palavra" acima do limite (o 422 `value_error` em `answer`), sinal de erro do modelo |

**Como `judge_item()` julga** (`python/fluency/judge/item.py`):

- **Hesitações:** `uh` e `um`, em qualquer caixa, saem antes de tudo, com a vírgula em volta (*He, um, work* → *He work*, para a regra fixa ver). Reticências e dois-pontos colados saem junto, e o fim de frase fica (*Where you work, um?* continua pergunta). *umbrella*, *mum*, *uh-huh* e *um-hum* não são hesitação. Nenhuma forma do conteúdo tem essas palavras, e um teste confere.
- **Vazio:** sem nenhuma palavra depois disso, é `nao_reconhecido` em todos os tipos.
- **`span`, `start` e `end`** dos achados falam do texto que as regras fixas veem: a resposta sem hesitações, com os apóstrofos curvos trocados pelo reto e os espaços colapsados; as maiúsculas ficam. `start` e `end` contam nesse texto, em pontos de código (o índice de texto do Python). Por isso o `span` nem sempre aparece igual na transcrição (*He, um, doesn’t works* dá *doesn't works*): para marcá-lo na tela, procure-o nela com essa tolerância.

**Limites do pedido** (valores aprovados pelo usuário em 2026-11-03; os números são medidos, menos onde se diz):

| Limite | Padrão | De onde vem |
|---|---|---|
| `answer_max_chars` | 1.000 | A resposta mais longa de todo o material (3.030 frases: formas, baterias e conjunto de referência) tem 76 caracteres. 1.000 são cerca de 170 palavras, um minuto de fala pela estimativa do Claude. Com ele, o pior caso achado de moldes e regras fixas foi de cerca de 25 ms por resposta, em 84.660 tentativas construídas a partir dos moldes. |
| `word_max_chars` | 64 | A maior palavra do CMUdict tem 28 caracteres. Acima de 64 é base64 ou lixo, e não fala (o dobro, com folga, é estimativa do Claude). |
| `item_id_max_chars` | 64 | Estimativa do Claude: os IDs de hoje têm 7. |
| `body_max_bytes` | 6.128 | Não se configura: sai dos outros, `answer_max_chars × 6 + item_id_max_chars + 64`. São 6 bytes por caractere da resposta (um `\uXXXX`), 1 por caractere do `item_id` e 64 para os nomes dos campos e a pontuação. É conferido antes de ler o corpo, então áudio não chega à memória. |

- **Para mudar um limite:** ponha a variável no ambiente do `Judge`, como o `JUDGE_PACK`: `JUDGE_ANSWER_MAX_CHARS`, `JUDGE_WORD_MAX_CHARS` ou `JUDGE_ITEM_ID_MAX_CHARS`. Na máquina, ela vai antes do `uvicorn`; no Docker, no `environment` do serviço `judge`, no `docker-compose.yml`. Sem a variável, ou com ela vazia, vale o padrão. Um valor que não seja um inteiro maior que zero impede a subida, e a mensagem diz a variável e o padrão. Ao subir, o serviço registra no log os limites em uso.
- **O que cabe no corpo (Judge):** todo pedido do app. Ele manda UTF-8 cru (o Jason só escapa aspas, barra invertida e caracteres de controle): um caractere ocupa até 4 bytes, ou 6 quando é de controle e vira `\u00XX`, e os IDs do conteúdo são ASCII. A conta não fecha em dois casos, nenhum deles do app: um `item_id` com caracteres fora do ASCII, que ocupam mais de 1 byte; e, num JSON só com ASCII (o padrão do `json.dumps` do Python), um caractere fora do BMP, como um emoji, que vira um par de `\uXXXX`, com 12 bytes. Nesses casos, um pedido dentro dos limites de caracteres pode levar 413.

## `contracts/speech/v1.json`: o contrato da transcrição

O que o serviço de transcrição (`python/fluency/services/speech.py`) recebe e responde ([07](../docs/07-pontos-em-aberto.md), item 62). O teste do Python (`test_speech_contract.py`) confere cada exemplo contra o serviço de verdade, e o Elixir usa o mesmo arquivo e as mesmas fixtures. Mudança que quebra quem consome vira um `v2.json`.

- **O pedido** é o FLAC da tentativa, cru no corpo, com `Content-Type: audio/flac` e `Content-Length`: 16 kHz, mono, 16 bits, sem o item nem a resposta esperada. O STREAMINFO precisa declarar o número de amostras, que dá a duração antes de decodificar. O MD5 das amostras, se declarado, é conferido.
- **A resposta** traz, numa chamada só, as duas transcrições (`display` e `proof`), cada uma com `model`, `text`, `words` (`word`, `start_ms`, `end_ms`) e `time_step_ms`. Junto vêm `origin` (`local` ou `fake`), `speech_code_sha256`, `config_sha256`, `audio` (`duration_ms` e `samples_sha256`) e `timing_ms`.
- **A regra das palavras:** `0 ≤ start_ms ≤ end_ms ≤ duration_ms`, em ms inteiros, em ordem e sem sobreposição, e `text` é sempre as palavras juntadas por um espaço. O serviço só corta o fim da última palavra na duração; qualquer outro desvio do motor vira 500. Os tempos são brutos: o Elixir calcula as pausas.
- **O motor falso** (`SPEECH_ENGINE=scripted`) confere e decodifica o áudio de verdade, mas tira o texto do cabeçalho `X-Fake-Transcript`, o JSON `{"display": …, "proof": …}` em UTF-8 e base64url, com tempos determinísticos e `origin: fake`. Ele fica fora da imagem e fora do `speech_code_sha256`.
- **Privacidade:** o serviço não abre arquivo ao transcrever (o áudio fica em memória) e não põe áudio nem texto em log, erro ou traceback, nem no log de acesso do uvicorn. Os testes conferem com marcas no texto e nos metadados do FLAC.

| Chave | O que é |
|---|---|
| `audio` | O formato do corpo: tipo, taxa, canais e bits |
| `limits` | Os padrões, iguais aos do serviço (`Limits`), e como mudá-los |
| `order` | A ordem em que os erros são conferidos |
| `fake_transcript` | O cabeçalho do motor falso, com um exemplo do JSON e do valor em base64url |
| `words` | A regra das palavras |
| `values` | `origin`, `status`, `error`, os motivos de `invalid_audio` e de `invalid_fake_transcript` e as chaves de `timing_ms` |
| `volatile` | Os campos que mudam com o código e o motor (`speech_code_sha256`, `config_sha256`, `timing_ms`, `problems`). Nos exemplos são amostras: confira o formato. |
| `fields` | Os campos de cada corpo |
| `states` | O estado do motor em cada exemplo: `ready`, `loading`, `unavailable` ou `failing` |
| `fixtures` | O que é cada arquivo de `fixtures/` |
| `examples` | `name`, `state`, `method`, `path`, `request` (`content_type`, `fake_transcript` ou `fake_transcript_header`, e `body` com `fixture`, `utf8` ou `filler_bytes`), `status` e `response` |

| Rota | Respostas |
|---|---|
| `POST /v1/transcribe` | 200 com as duas transcrições; 413 `body_too_large` (acima do limite, ou enviado em partes, com `Transfer-Encoding`, em que o tamanho não se confere), antes de ler o corpo; 415 `unsupported_media_type`; 422 `invalid_fake_transcript` (só no motor falso), `invalid_audio` com `reason` (`not_flac`, `sample_rate`, `channels`, `bits_per_sample`, `unknown_length`, `corrupt`, `md5_mismatch`) ou `audio_too_long`; 500 `transcription_failed`, sem a mensagem do motor; 503 `loading` ou `unavailable` |
| `GET /v1/health` | 200 com `status: ok`, `origin`, `config_sha256`, os modelos, `speech_code_sha256` e os limites; 503 em `loading` e em `unavailable`, este com `problems` |

**Uma transcrição por vez:** um lock segura só o motor. A conferência e a decodificação ficam fora dele, então um áudio inválido é recusado sem esperar a vez. A espera aparece em `timing_ms.queue`.

**O `speech_code_sha256`** cobre todo `*.py` de `python/fluency/speech/` e das subpastas, menos o `engines/scripted.py`. A camada HTTP fica fora, como a do julgamento. Um teste recusa arquivo que não seja `.py` nessa pasta, porque ele mudaria a transcrição sem mudar o hash.

**Limites do pedido** (o limite de duração é do usuário, 2026-11-03; a conta do corpo é do Claude):

| Limite | Padrão | De onde vem |
|---|---|---|
| `max_duration_ms` | 60.000 | A gravação de um drill vai até 60 s ([03](../docs/03-requisitos-do-app.md#ouvinte-exigente), "Gravação"). Muda com `SPEECH_MAX_DURATION_MS`. A duração é a do STREAMINFO, em ms inteiros, arredondada para baixo. |
| `body_max_bytes` | 2.105.536 | Não se configura: `max_duration_ms × 34 + 65.536`. No pior caso, o FLAC guarda as amostras cruas, 32 bytes por ms a 16 kHz e 16 bits; mais 1/16 para os cabeçalhos dos quadros (o que cobre quadros de até 160 amostras; a libFLAC usa 1.152 ou mais) e 64 KiB para os metadados. É conferido antes de ler o corpo. |

- **Para mudar o limite:** `SPEECH_MAX_DURATION_MS` no ambiente do serviço, antes do `uvicorn`. Sem a variável, ou com ela vazia, vale o padrão. Um valor que não seja um inteiro maior que zero impede a subida, e a mensagem diz a variável e o padrão. Ao subir, o serviço registra no log os limites em uso.
- **Para rodar na máquina**, de `python/`: `SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 5002`. Sem `SPEECH_ENGINE`, o serviço não sobe.

**As fixtures** (`contracts/speech/fixtures/`) são só silêncio e senoide, nunca voz (regra 1). Saem de `python/tests/flac_writer.py`, um codificador FLAC mínimo só com a biblioteca padrão, então os bytes não dependem de biblioteca nenhuma e o decodificador do serviço é conferido contra um codificador independente. Um teste compara cada arquivo com o gerador, byte a byte. Para gravar de novo, de `python/`: `uv run python tests/flac_writer.py` (com `--check`, só confere).

## `tmp/packs/`: o pacote de conteúdo

Os arquivos que o app e o `Judge` usam ([03](../docs/03-requisitos-do-app.md#conteúdo); [07](../docs/07-pontos-em-aberto.md), item 53). **É gerado pelo `fluency.content.make_pack` e não se edita à mão.** Fica fora do git: sai de novo de qualquer commit.

```
tmp/packs/
├── current -> 2026.10.30-1     link trocado de uma vez, depois que a versão nova está pronta
└── 2026.10.30-1/
    ├── manifest.json
    ├── cmudict/                cmudict.dict e LICENSE
    └── content/
        ├── packs/week-01/items.jsonl
        ├── rules/rules.jsonl
        ├── linters/            linters.json e lexicon.json
        ├── frames/slots.json
        └── contractions/contractions.json
```

- **A mesma estrutura de `data/`:** com `FLUENCY_DATA=tmp/packs/current`, o mesmo código lê o pacote. O caminho é resolvido na importação, então quem já abriu fica na versão que abriu.
- **O serviço troca de pacote sem reiniciar:** `fluency.judge.pack.Pack` lê uma pasta, com as próprias lacunas, regras fixas e cache, sem passar pelo `FLUENCY_DATA`. O `JUDGE_PACK` diz a pasta (padrão: `tmp/packs/current`), e o link é resolvido uma vez por leitura, para nunca misturar duas versões.
- **Ficam de fora:** o que serve só para montar ou medir: `handwritten.json`, `registers.json`, baterias, verificações, os `REVIEW.md` e `EVAL.md`, o conjunto de referência e o retrato.
- **Recusas:** árvore do git suja (com cada arquivo novo pelo nome, sem ler a configuração do git da máquina), qualquer item, regra ou ficha que não esteja em `reviewed` ou que tenha um campo que a carga do app recusa, dizendo qual, e julgamento diferente do retrato (`fluency.judge.snapshot`).
- **Sem mudança, sem versão nova:** com o conteúdo e o código do julgamento iguais aos do `current`, o comando só avisa. Um commit só de documentação não gera versão. O código do julgamento é `python/fluency/judge/*.py`, menos o `snapshot.py`; a camada HTTP (`python/fluency/services/`) não muda resultado e fica de fora.
- **Versão:** data local e sequência do dia (`2026.10.30-1`, regra 6 da carga).
- **O app lê daqui:** `CONTENT_PACK` diz a pasta (`/packs/current` no Docker; na máquina, `tmp/packs/current`), e a carga é um comando ([08](../docs/08-construcao-do-app.md#carga-do-pacote)). Ele guarda os itens, as regras, as fichas e a contagem das regras fixas, e nunca as listas do julgamento. **Um campo novo em item, regra ou ficha precisa entrar primeiro no app:** a carga recusa campo desconhecido, para ele não se perder em silêncio. O `make_pack` recusa o mesmo, para um pacote que o app não carrega nunca virar o `current`; as listas dele são o `ITEM_FIELDS` do `build_week01.py` e o `REQUIRED` e o `OPTIONAL` do `validate_rules.py` e do `validate_contractions.py`.

`manifest.json`:

| Campo | O que é |
|---|---|
| `version` | A versão, igual ao nome da pasta |
| `commit` | O commit do git de onde o pacote saiu |
| `created_at` | Quando foi gerado, em UTC |
| `content_sha256` | Hash dos pares caminho e `sha256` de `files`, em ordem de caminho. Não depende do commit nem da data. |
| `judge_code_sha256` | Hash do código do julgamento |
| `files` | Caminho → `sha256` e `bytes` |

O `make_pack --verify [pasta]` confere um pacote e recusa arquivo alterado, a mais ou a menos, link simbólico, manifesto adulterado e pacote gerado com outro código do julgamento.

## `reminders/fluency-lab.ics`

Os lembretes provisórios até o app existir, para adicionar ao calendário do celular. **É gerado por `python/fluency/reminders/make_ics.py`:** para mudar dias e horários, edite `EVENTS` no script e rode de novo.

## Como regenerar e validar

Sempre da raiz do repositório, no formato `PYTHONPATH=python python3 -B -m fluency.<pacote>.<script>`. O `-B` evita gravar `__pycache__`. O passo a passo do setup está no [README](../README.md#desenvolvimento). Os testes rodam com `bin/mise-local exec -- sh -c 'cd python && uv run --extra judge --extra speech pytest'`; os extras trazem o FastAPI e o `soundfile`, porque os testes sobem os dois serviços.

| Comando | O que faz | Grava | Precisa do download |
|---|---|---|---|
| `fluency.content.build_week01` | Monta a lição 1 e confere os itens | `items.jsonl` e `REVIEW.md` da lição | Tier 1 (ManyThings e Octanove) |
| `fluency.content.validate_rules` | Valida as regras | `rules/REVIEW.md`, só sem erro | Não |
| `fluency.content.validate_contractions` | Valida as fichas | `contractions/REVIEW.md`, só sem problema | Tier 1 (`ipa_dict`) |
| `fluency.content.eval_linters [--scan N] [--report data/content/linters/EVAL.md]` | Testes das regras fixas e conjunto de referência; com `--scan`, frases do Tatoeba | Só com `--report` | Só com `--scan` (Tatoeba) |
| `fluency.content.eval_frames [--battery <arquivo>] [--all]` | Julga uma bateria (sem `--battery`, a `frame-battery.jsonl`) | Nada | Não |
| `fluency.content.make_pack [--verify [pasta]]` | Gera o pacote de conteúdo; com `--verify`, confere um pacote | `tmp/packs/` | Não |
| `fluency.judge.snapshot --write` / `--check` | Grava ou compara o retrato do julgamento | `contracts/judge/snapshot.jsonl`, só com `--write` | Não |
| `python/tests/flac_writer.py [--check]`, de `python/` | Grava ou confere as fixtures de áudio sintético da transcrição | `contracts/speech/fixtures/`, só sem `--check` | Não |
| `fluency.judge.frames` | Testes internos dos moldes | Nada | Não |
| `fluency.judge.lint "<frase>"` | Mostra as regras fixas que disparam | Nada | Não |
| `fluency.content.apply_rule_changes <changes.json> [--sources …]` | Aplica um arquivo de mudanças às regras | `rules.jsonl` | Não |
| `fluency.golden_set.validate`, `render`, `score`, `score_stt` | O conjunto de referência ([README](golden-set/README.md)) | `render` e os `--report` | Não |
| `fluency.pipeline.fetch --tier N` / `--only <id>` / `--list` | Baixa as fontes de `sources.json` | `tmp/downloads/` e o manifesto | — |
| `fluency.pipeline.catalog refresh` / `status` / `select` / `fetch` | Atualiza, mostra, marca e baixa os episódios | Os catálogos; o `fetch` também `tmp/downloads/feeds/` e o manifesto | — |
| `fluency.reminders.make_ics` | Gera os lembretes | `reminders/fluency-lab.ics` | Não |

**Depois de mudar o código do julgamento** (`python/fluency/judge/`), os resultados não podem mudar sem intenção, porque o serviço do app usa o mesmo código ([07](../docs/07-pontos-em-aberto.md), item 51). Confira:

1. Os testes do Python passam. Eles rodam `fluency.judge.snapshot --check`, os testes internos dos moldes, o `eval_linters` e as baterias sobre um pacote gerado;
2. `fluency.golden_set.validate` dá 0 erros;
3. `fluency.content.build_week01` e os validadores deixam o `git status` limpo.

Se a mudança no resultado for intencional, grave o retrato com `--write` e confira o diff antes do commit.

## Caminhos antigos → novos

Os registros históricos (`verification-*.md`, `changes-*.json`, o [doc 09](../docs/09-revisao-critica-2026-10-24.md)) citam os caminhos de antes da reorganização das pastas (2026-10-27).

| Antes | Agora |
|---|---|
| `content/scripts/<script>.py` | `python/fluency/content/<script>.py` |
| `content/scripts/lint.py`, `content/scripts/frames.py` | `python/fluency/judge/lint.py`, `python/fluency/judge/frames.py` |
| `golden-set/scripts/gs_common.py` | `python/fluency/golden_set/common.py`. O normalizador (`normalize`, `tokens`) foi para `python/fluency/judge/normalize.py`. |
| `golden-set/scripts/<script>.py` | `python/fluency/golden_set/<script>.py` |
| `pipeline/fetch.py`, `pipeline/catalog.py` | `python/fluency/pipeline/` |
| `reminders/make_ics.py` | `python/fluency/reminders/make_ics.py` |
| `content/<pasta>/` | `data/content/<pasta>/` |
| `golden-set/<arquivo>` | `data/golden-set/<arquivo>` |
| `pipeline/` (`sources.json`, `feeds.json`, `manifest.lock.json`, `catalog/`, `candidates-*.md`) | `data/pipeline/` |
| `reminders/fluency-lab.ics` | `data/reminders/fluency-lab.ics` |
| `data/tier<N>/…`, `data/feeds/…` (downloads) | `tmp/downloads/tier<N>/…`, `tmp/downloads/feeds/…` |
| `data/tier1/cmudict/cmudict.dict`, usado pela regra do *a/an* | `data/cmudict/cmudict.dict` (cópia commitada) |
| Chaves do manifesto `data/tier1/…`, `data/feeds/…` | `tier1/…`, `feeds/…`, relativas a `tmp/downloads/` |
| `python3 content/scripts/build_week01.py`; `cd golden-set && python3 scripts/validate.py` | `PYTHONPATH=python python3 -B -m fluency.content.build_week01`; `… -m fluency.golden_set.validate`, da raiz |
