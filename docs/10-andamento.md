# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-25.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. As decisões ficam em [07](07-pontos-em-aberto.md); aqui fica só o estado e o próximo passo.

## Estado

**Lição 1** (`content/packs/week-01/`): as correções das três verificações estão aplicadas, e os 100 itens estão `reviewed` desde 2026-10-25, por decisão do usuário.
- **Como o status é definido:** vem do campo `status` de `handwritten.json`. O build volta a lição para `draft` se encontrar qualquer problema.
- **Lacunas abertas:** a resposta aceita só por uma lacuna aberta também vai para a revisão diária (`via_open_slot()` em `frames.py`, decisão registrada em [03](03-requisitos-do-app.md#respostas-pessoais-moldes)). O `eval_frames.py` mostra quantas são: na bateria cega nova, as 11 erradas aceitas e 54 das 202 certas.

**Contrações** (`content/contractions/`): 70 fichas escritas e aprovadas pelo usuário em 2026-10-25, `reviewed` no mesmo dia, depois de duas verificações. A validação é `content/scripts/validate_contractions.py`, que também gera o `REVIEW.md` e confere se as regras citadas existem.
- **1ª verificação** (`verification-1.md`, Fable), aplicada com o OK do usuário: das 70 fichas, 61 estavam certas e 9 foram corrigidas.
  - **Erros de conteúdo do Claude:** em *he's*, "'s + particípio = has" (falso em *he's married*); em *wanna*, "só com I, you, we e they" (proibia *Does he wanna come?*).
  - **Avisos amenizados:** *weren't*, *you're*, *gonna*.
  - **Formas a mais:** *dunno* britânico, *wasn't* americano, e o aviso do *th* em *that'll* e *that'd*.
  - **Chave de leitura:** o "â" é sem nasal; o "é" também representa o /æ/; o "i" antes de vogal é o *y*; a linha do "D" ficou completa.
- **Acréscimos do Claude, aprovados pelo usuário e confirmados na 2ª verificação:**
  - *let's not* (e o erro *Let's don't*);
  - *'s* = *does* em *what's* e *how's*, sem o rótulo "americano";
  - *'d rather* no *I'd*;
  - as regras P-TH, P-H-R, P-AE-EH, P-I-IH e P-FINAL-L-TI ligadas às fichas em que o som aparece.
- **2ª verificação** (`verification-2.md`, Fable, com uma releitura independente antes de ver a 1ª): das 70 fichas, 65 estavam certas e 5 foram corrigidas, todas por leitura pelas regras do português:
  - *mustn't* "Mâsant" → "Mâssant", porque "s" entre vogais vira z;
  - "g" sempre de "gato" na chave e na ficha do *gimme*;
  - avisos do "di" ≠ "dji" no *didn't* e do "m" final no *I'm*;
  - *dunno* com as duas tonicidades nas duas variedades.
- **IPA:** todo o IPA americano e britânico foi confirmado. As 5 notas do validador são variantes do ipa_dict; o *kinda* /ˈkɪndə/ de lá é outra palavra (um babuíno).
- **2ª verificação** (`verification-2.md`, Fable): dos 66 itens alterados, 37 estavam certos, 29 foram corrigidos e nenhum saiu.
  - **Frases novas e moldes:** entraram formas a mais no W01-002, 005, 013 (*authorization*) e 019 (*sometimes* no fim), além dos 25 moldes, das listas e dos padrões dos apêndices A a C.
  - **Listas novas em `slots.json`:** LOC, EMPLOYER, TECH_LIST, NO_PLACE, APPROX e MONTH. *at the army*, *in Nubank*, *in home*, *his/her* trocado e o Yes/No contraditório não passam mais.
  - **Exceção no W01-069:** o item desliga a LN-HAVE-AGE (`linters_off`), porque *I have 8 years* ali é de experiência; a resposta cai em não reconhecido.
- **Estrutura e bons exemplos** (aprovados pelo usuário em 2026-10-25, ainda `draft`): cada pergunta pessoal ganhou dois campos.
  - `structure`: 1 a 3 modelos com lacunas (*I'm a/an [job].*), mostrados depois de uma resposta não reconhecida.
  - `examples`: 2 bons exemplos, que somados à resposta modelo dão 3, de situações diferentes.
  - O build confere que cada exemplo e cada estrutura preenchida com um valor típico (`STRUCTURE_FILL` em `build_week01.py`) casam com um molde e não disparam regra fixa.
- **3ª verificação** (`verification-3.md`, Fable), aplicada com o OK do usuário em 2026-10-25: das 25 perguntas, 10 estavam certas e 15 foram corrigidas.
  - **Erro de conteúdo do Claude:** a estrutura "He/She lives in the [country]." ensinava *the* antes de país (*in the Brazil*). Virou "He/She lives in [country].", e o valor de teste passou a ser *Brazil*, porque *United States* era a exceção que deixava o build passar.
  - **Outras estruturas:** a do W01-062 troca *always* por *sometimes* (*always* não responde *How often?*); a do W01-059 virou opções de escolha (*[cold/chilly/freezing]*).
  - **13 respostas certas que o molde não reconhecia:** *twice a week*, *a quarter to seven*, *the CTO of*, *French bread*, *with my kids*, *pretty well* etc. A lista nova COMPANION entrou em `slots.json`.
- **O que mudou na verificação 1, em relação à versão verificada antes:** 34 itens ficaram iguais e 66 mudaram:
  - 5 frases novas em português → inglês: W01-005, 006, 013, 019 e 025;
  - 9 frases português → inglês corrigidas;
  - 3 transformações;
  - os 25 moldes;
  - 24 frases-ponte, com 139 alternativas somadas.
- **`handwritten.json`:**
  - `cue_pt_keep` fixa 25 frases: as 20 verificadas e as 5 novas, aprovadas pelo usuário. O build só sorteia vagas abertas, então uma exclusão não embaralha mais o tema inteiro.
  - `cue_pt_fix` guarda as correções por frase em português.
  - `cue_pt_exclude` tem as 7 frases recusadas.
  - Nas transformações, `extra` guarda formas a mais por passo.
- **Moldes:**
  - As listas fechadas ficam em `content/frames/slots.json`.
  - Os padrões e a função `judge()`, com os três resultados, ficam em `content/scripts/frames.py`.
  - As listas do Fable foram corrigidas onde a combinação livre aceitava erro: *a bread*, *two friend*, *a police*, *It's very raining*, *at bank*, *in USA*.
- **Bateria** (`frame-battery.jsonl`): 400 respostas certas e 212 erradas, incluindo 60 sondas do Claude. `content/scripts/eval_frames.py` mede:
  - certas: 399 aceitas e 1 não reconhecida, sem falso positivo das regras fixas;
  - erradas: 42 pegas por regra fixa, 170 não reconhecidas (vão para a revisão) e nenhuma aceita;
  - **a bateria não é cega:** foi escrita por quem conhecia os moldes.
- **Bateria cega** (`frame-battery-blind.jsonl`, 402 certas e 200 erradas, escrita por um agente que não viu os moldes). Rodar com `eval_frames.py --battery content/packs/week-01/frame-battery-blind.jsonl`:
  - certas: 166 aceitas (41%; eram 136 antes da 2ª verificação e 157 antes da 3ª) e 236 não reconhecidas, sem falso positivo das regras fixas;
  - erradas: 27 pegas por regra fixa, 162 não reconhecidas e **11 aceitas como certas**.
  - **A 11ª veio da 3ª verificação:** *I'm preparing a presentation to the Friday*, porque o verbo *preparing* entrou no W01-061 seguido da lacuna aberta. O verificador não viu esse caso nas respostas que ele mesmo escreveu.
  - **As outras 10 aceitas** passam pelas lacunas abertas, que o usuário decidiu manter:
    - profissão: *I'm a medical*, *engineer of software*, *chef of kitchen*, *analyst of systems*, *backend developer pleno*;
    - tarefa: *a relatory*;
    - lugar: *near of my house*;
    - motivo depois de *because*: *I concentrate me better*, *far of the office*, *I economize two hours*.
  - A 2ª verificação fechou 4 das 10 da rodada anterior e abriu 4 novas (*near of* e as 3 do *because*). Nas respostas que o próprio Fable escreveu, ele mediu 0 erradas aceitas: a mesma lição da bateria anterior.
  - **Para medir de novo depois de mudar os moldes, use uma bateria cega nova.** Quem já viu os erros desta não escreve mais às cegas.
  - Foi por causa da bateria cega que o usuário mudou a decisão: o não reconhecido não conta, e a estrutura aparece depois dele ([03](03-requisitos-do-app.md#respostas-pessoais-moldes)).
- **Bateria cega nova** (`frame-battery-blind-2.jsonl`, 400 certas e 200 erradas, escrita em 2026-10-25 por outro agente que não viu os moldes, depois da 3ª verificação). Medida uma vez, sem mexer nos moldes por causa dela:
  - certas: 202 aceitas (50%) e 198 não reconhecidas, sem falso positivo das regras fixas;
  - erradas: 26 pegas por regra fixa, 163 não reconhecidas e **11 aceitas como certas** (5,5%), todas pelas lacunas abertas: *He's a lawyer very good*, *a new funcionality*, *for process payments*, *the datas*, *a developer pleno*, *near of my house*, *my current role is of tech lead*, *very complicate*, *very stressing*, *see my colleagues personally*, *for to study*;
  - a regra fixa nova do *Yes, I'm.* pegou a resposta.
- **Regras fixas:** 92 no total, com 0 falso positivo no conjunto de referência e 0 disparo das novas no Tatoeba (`content/linters/EVAL.md`).
  - As 3 novas da 2ª verificação:
    - LN-FOR-BASE-VERB (*for improve*), ligada à R-VP-PURPOSE;
    - LN-EXPERIENCE-IN-JOB (*experience in backend developer*), ligada à R-EXPERIENCE-AS;
    - LN-SHORT-ANS-CONTRACTION (*Yes, I'm.*), ligada à P-CONTRACTIONS. Lê o texto original, antes do normalizador, e não confunde hesitação (*I'm... going*).
  - LN-JOB-MODIFIER-AFTER e LN-ADJ-AFTER-NOUN foram ampliadas: *developer Python*, *role is developer backend*, *a project very important*.
- **Regras** (`content/rules/verification/changes-v0.2.3.json`):
  - R-WO-ADJ-NOUN voltou a `reviewed`, com a fonte do British Council;
  - R-WO-FREQ-ADV ganhou a frase "*Sometimes* can also start or end the sentence". O texto do Fable dizia que *always* e *never* não abrem a frase, o que é falso no imperativo (*Always check your code*), e ficou de fora;
  - R-EXPERIENCE-AS é nova. O Claude acrescentou *with* + área ou ferramenta, porque a resposta modelo do W01-069 usa *experience with backend development*;
  - depois da 3ª verificação, as duas passaram a `reviewed` (`changes-v0.2.4.json`), e a R-EXPERIENCE-AS ganhou a frase sobre o britânico *experience of*. Agora as 135 regras estão `reviewed`.
- **Normalizador** (`golden-set/scripts/gs_common.py`): OK = okay e % = percent.

**Downloads** (`pipeline/catalog.py`, `pipeline/feeds.json` e as listas marcáveis em `pipeline/catalog/*.md`):
- **A primeira parte está completa:** 740 arquivos, 7,7 GB, e o manifesto confere com o disco.
  - BBC: 332 de 346.
  - VOA: 248.
  - TED: 100 palestras.
  - Changelog: 10 de cada um dos 5 programas.
  - CoRecursive: 10.
- **Os 14 episódios que faltam da BBC não têm página no site:** são episódios só de podcast, em datas fora do padrão, ou semanas que não aparecem na listagem (por exemplo, `ep-260122` e `ep-250130`). Ficam na lista com a nota "falhou".
- **No TED:** o feed também traz episódios de outros podcasts da TED (Audio Collective) sem transcrição. Agora eles aparecem como "sem transcrição" e não podem ser selecionados.
- **Não rode dois `fetch` ao mesmo tempo.** O manifesto agora é relido antes de cada gravação, e o `fetch` registra arquivos que já estavam completos no disco, mas é melhor evitar.
- As transcrições da BBC não são palavra por palavra (aviso da própria BBC). Isso importa para shadowing e para o alinhamento com o áudio.
- **Fontes novas** (item 46): adaptadores prontos e a seleção inicial baixada em 2026-10-25: 221 episódios, 10,8 GB, conferidos com o manifesto (áudio e transcrição). Um episódio do Short Wave falhou por tempo esgotado e veio na segunda rodada.

  | Fonte (`id`) | Como acha a transcrição | Com transcrição | Marcados |
  |---|---|---|---|
  | Signals and Threads (`signals_threads`) | link para signalsandthreads.com na descrição; sem ele, o título como slug, conferido no site | 31 de 33 (os 2 que faltam são trailers) | todos os 31, 2,1 GB |
  | Short Wave (`short_wave`) | `npr.org/transcripts/<id>`, com o id tirado do link; respeita o `robots.txt` da NPR | 1.576 de 1.580 | os 100 mais recentes, 1,2 GB |
  | Elixir Wizards (`elixir_wizards`) | tag `podcast:transcript`; grava `transcript.txt` | 173 de 209 | os 60 mais recentes, 4,3 GB |
  | The Joy of Why (`joy_of_why`) | link do feed nos episódios antigos; nos outros, o post da tag "The Joy of Why" na API do WordPress da Quanta com o mesmo título (ou quase igual, na mesma data) | 73 de 77 | os 30 mais recentes, 3,2 GB |

  - Uma transcrição de amostra de cada fonte foi conferida: texto completo, com os falantes.
  - A Elixir Wizards muda o formato da transcrição entre temporadas: são três formatos (nota em `feeds.json`).
  - **Propaganda no Short Wave:** o áudio do link do feed vem com uns 2,4 min de propaganda inserida na hora do download (705 s, contra 560 s do episódio), e ela não está na transcrição.
    - **Decisão do usuário (2026-10-25):** usar o endereço direto do arquivo (`audio_host` em `feeds.json`), que vem sem propaganda e igual à transcrição.
    - 6 episódios de 2023 ficam no endereço de rastreio, porque estão em outro servidor da NPR; nenhum deles está marcado.
  - Nas outras três fontes, o tamanho servido bate com o do feed.

**Lembretes:** `reminders/fluency-lab.ics`, gerado por `reminders/make_ics.py`, para importar no calendário do celular.

**Medição do mês 0:** falta o usuário gravar os 3 monólogos e fazer o EF SET ([02](02-plano-de-estudos.md#medição)).

## Próximos passos, em ordem

1. **Lembretes extras** para o usuário decidir (ele pediu sugestões):
   - revisão diária e auditoria semanal (preparar o pacote para o Claude);
   - backup atrasado ou com falha.
2. **Dicas de ouro na conversa** (item 48): decidir as salvaguardas propostas em [03](03-requisitos-do-app.md#conversa). São três: cartão ao lado da conversa, biblioteca de dicas revisadas e áudio real do material local (um "YouGlish local") antes da voz sintética.
3. **Pendentes antigos:** mínimo de material por tema (item 30), importador (item 2), dicionário híbrido, nível CEFR nos itens do conjunto de referência (item 25).

## Comandos úteis

```bash
python3 pipeline/catalog.py status                  # o que está marcado e o que já foi baixado
python3 pipeline/catalog.py fetch                   # baixa o que está marcado (retoma)
python3 pipeline/catalog.py select --only <fonte> --latest N
python3 -B content/scripts/build_week01.py          # monta a lição 1
python3 -B content/scripts/eval_frames.py           # mede os moldes na bateria (--all lista as não reconhecidas)
python3 -B content/scripts/validate_contractions.py # valida as fichas de contrações e gera o REVIEW.md
python3 -B content/scripts/eval_linters.py --scan 3000000 --report content/linters/EVAL.md   # regras fixas
python3 reminders/make_ics.py                       # gera o .ics dos lembretes
```
