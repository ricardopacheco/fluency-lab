# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-25.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. As decisões ficam em [07](07-pontos-em-aberto.md); aqui fica só o estado e o próximo passo.

## Estado

**Lição 1** (`content/packs/week-01/`): as correções das verificações 1 e 2 estão aplicadas. Tudo continua `draft`.
- **2ª verificação** (`verification-2.md`, Fable): dos 66 itens alterados, 37 estavam certos, 29 foram corrigidos e nenhum saiu.
  - **Frases novas e moldes:** entraram formas a mais no W01-002, 005, 013 (*authorization*) e 019 (*sometimes* no fim), além dos 25 moldes, das listas e dos padrões dos apêndices A a C.
  - **Listas novas em `slots.json`:** LOC, EMPLOYER, TECH_LIST, NO_PLACE, APPROX e MONTH. *at the army*, *in Nubank*, *in home*, *his/her* trocado e o Yes/No contraditório não passam mais.
  - **Exceção no W01-069:** o item desliga a LN-HAVE-AGE (`linters_off`), porque *I have 8 years* ali é de experiência; a resposta cai em não reconhecido.
- **Estrutura e bons exemplos** (aprovados pelo usuário em 2026-10-25, ainda `draft`): cada pergunta pessoal ganhou dois campos.
  - `structure`: 1 a 3 modelos com lacunas (*I'm a/an [job].*), mostrados depois de uma resposta não reconhecida.
  - `examples`: 2 bons exemplos, que somados à resposta modelo dão 3, de situações diferentes.
  - O build confere que cada exemplo e cada estrutura preenchida com um valor típico (`STRUCTURE_FILL` em `build_week01.py`) casam com um molde e não disparam regra fixa.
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
  - certas: 157 aceitas (39%; eram 136 antes da 2ª verificação) e 245 não reconhecidas, sem falso positivo das regras fixas;
  - erradas: 27 pegas por regra fixa, 163 não reconhecidas e **10 aceitas como certas**.
  - **As 10 aceitas** passam pelas lacunas abertas, que o usuário decidiu manter:
    - profissão: *I'm a medical*, *engineer of software*, *chef of kitchen*, *analyst of systems*, *backend developer pleno*;
    - tarefa: *a relatory*;
    - lugar: *near of my house*;
    - motivo depois de *because*: *I concentrate me better*, *far of the office*, *I economize two hours*.
  - A 2ª verificação fechou 4 das 10 da rodada anterior e abriu 4 novas (*near of* e as 3 do *because*). Nas respostas que o próprio Fable escreveu, ele mediu 0 erradas aceitas: a mesma lição da bateria anterior.
  - **Para medir de novo depois de mudar os moldes, use uma bateria cega nova.** Quem já viu os erros desta não escreve mais às cegas.
  - Foi por causa da bateria cega que o usuário mudou a decisão: o não reconhecido não conta, e a estrutura aparece depois dele ([03](03-requisitos-do-app.md#respostas-pessoais-moldes)).
- **Regras fixas:** 92 no total, com 0 falso positivo no conjunto de referência e 0 disparo das novas no Tatoeba (`content/linters/EVAL.md`).
  - As 3 novas da 2ª verificação:
    - LN-FOR-BASE-VERB (*for improve*), ligada à R-VP-PURPOSE;
    - LN-EXPERIENCE-IN-JOB (*experience in backend developer*), ligada à R-EXPERIENCE-AS;
    - LN-SHORT-ANS-CONTRACTION (*Yes, I'm.*), ligada à P-CONTRACTIONS. Lê o texto original, antes do normalizador, e não confunde hesitação (*I'm... going*).
  - LN-JOB-MODIFIER-AFTER e LN-ADJ-AFTER-NOUN foram ampliadas: *developer Python*, *role is developer backend*, *a project very important*.
- **Regras** (`content/rules/verification/changes-v0.2.3.json`):
  - R-WO-ADJ-NOUN voltou a `reviewed`, com a fonte do British Council;
  - R-WO-FREQ-ADV ganhou a frase "*Sometimes* can also start or end the sentence" e voltou a `draft`. O texto do Fable dizia que *always* e *never* não abrem a frase, o que é falso no imperativo (*Always check your code*), e ficou de fora;
  - R-EXPERIENCE-AS é nova e está em `draft`. O Claude acrescentou *with* + área ou ferramenta, porque a resposta modelo do W01-069 usa *experience with backend development*.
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
- **Fontes novas** (item 46): os adaptadores estão prontos e a seleção inicial está marcada, mas nada foi baixado ainda.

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

1. **Verificação do que ainda está em `draft`** (independente, com fontes; disparada em 2026-10-25, o relatório vai para `content/packs/week-01/verification-3.md`; depois, trazer as correções para o usuário decidir):
   - a estrutura e os bons exemplos das 25 perguntas pessoais: correção, naturalidade, nível A1–A2 e se a estrutura ensina a regra do item;
   - a R-WO-FREQ-ADV (frase do *sometimes*);
   - a R-EXPERIENCE-AS (nova, com o *with* acrescentado pelo Claude).
2. **Status da lição 1:** decidir com o usuário o que passa a `reviewed`. As frases, as transformações e as frases-ponte já passaram por duas verificações; os moldes ainda deixam passar os 10 erros da bateria cega.
3. **Baixar a seleção das fontes novas** (221 episódios, 10,8 GB; a estimativa anterior era ~9 GB). O download começou em 2026-10-25 com `python3 pipeline/catalog.py fetch --only signals_threads short_wave elixir_wizards joy_of_why`, que retoma de onde parou se for interrompido. No fim, conferir as falhas e o manifesto.

4. **Tabela de contrações** com a didática de pronúncia (item 44).
5. **Lembretes extras** para o usuário decidir (ele pediu sugestões):
   - revisão diária e auditoria semanal (preparar o pacote para o Claude);
   - backup atrasado ou com falha.
6. **Dicas de ouro na conversa** (item 48): decidir as salvaguardas propostas em [03](03-requisitos-do-app.md#conversa). São três: cartão ao lado da conversa, biblioteca de dicas revisadas e áudio real do material local (um "YouGlish local") antes da voz sintética.
7. **Pendentes antigos:** mínimo de material por tema (item 30), importador (item 2), dicionário híbrido, nível CEFR nos itens do conjunto de referência (item 25).

## Comandos úteis

```bash
python3 pipeline/catalog.py status                  # o que está marcado e o que já foi baixado
python3 pipeline/catalog.py fetch                   # baixa o que está marcado (retoma)
python3 pipeline/catalog.py select --only <fonte> --latest N
python3 -B content/scripts/build_week01.py          # monta a lição 1
python3 -B content/scripts/eval_frames.py           # mede os moldes na bateria (--all lista as não reconhecidas)
python3 -B content/scripts/eval_linters.py --scan 3000000 --report content/linters/EVAL.md   # regras fixas
python3 reminders/make_ics.py                       # gera o .ics dos lembretes
```
