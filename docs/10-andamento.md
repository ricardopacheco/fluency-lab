# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-25.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. As decisões ficam em [07](07-pontos-em-aberto.md); aqui fica só o estado e o próximo passo.

## Estado

**Lição 1** (`content/packs/week-01/`): as correções da verificação 1 estão aplicadas. Tudo continua `draft` até a 2ª verificação.
- **O que mudou em relação à versão verificada:** 34 itens estão iguais e 66 mudaram:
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
  - erradas: 42 pegas por regra fixa, 169 não reconhecidas (vão para a revisão) e 1 aceita (*experience in backend developer*);
  - **a bateria não é cega:** foi escrita por quem conhecia os moldes.
- **Regras fixas:** 89 no total. As 2 novas (LN-JOB-MODIFIER-AFTER e LN-ADJ-AFTER-NOUN) são ligadas à R-WO-ADJ-NOUN, que ganhou texto novo e voltou a `draft` (`content/rules/verification/changes-v0.2.2.json`).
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

**Lembretes:** `reminders/fluency-lab.ics`, gerado por `reminders/make_ics.py`, para importar no calendário do celular.

**Medição do mês 0:** falta o usuário gravar os 3 monólogos e fazer o EF SET ([02](02-plano-de-estudos.md#medição)).

## Próximos passos, em ordem

1. **2ª verificação da lição 1.** Entram:
   - os 66 itens novos ou alterados (a lista sai comparando `items.jsonl` com o do commit `112faa3`);
   - o texto novo da R-WO-ADJ-NOUN, com a fonte a conferir (Cambridge Grammar, *Compound nouns*);
   - as listas de `content/frames/slots.json`;
   - uma **bateria cega**: outro agente escreve respostas certas e erradas sem ver os moldes, e `eval_frames.py` mede.

   Pontos de atenção para o verificador:
   - *authorization* no W01-013 (correta, mais formal; entra ou não?);
   - a R-WO-FREQ-ADV diz "antes do verbo", mas *sometimes* também vai no começo (W01-019 aceita *Sometimes I translate…*);
   - *fruits* ficou fora da lista FOOD (*fruit* é o normal);
   - *very freezing* é tratado como erro (adjetivo extremo pede *really/absolutely*);
   - conflitos de a/an são esperados, porque o molde aceita *a* e *an* e a regra fixa decide.
2. **Fontes novas** (item 46): escrever o adaptador de transcrição de cada uma e marcar a seleção inicial. Os detalhes estão em `pipeline/candidates-2026-10-25.md`.

   | Fonte | Transcrição | Seleção inicial |
   |---|---|---|
   | Signals and Threads | slug do título, ou link na descrição do RSS | 29 episódios, ~1,9 GB |
   | Short Wave | `npr.org/transcripts/<id>`, com o id tirado do link | 100 mais recentes, ~1,2 GB |
   | Elixir Wizards | tag `podcast:transcript` (.txt) no RSS | ~60 mais recentes com transcrição, ~3,6 GB |
   | The Joy of Why | slug + `-AAAAMMDD` | 30 mais recentes, ~2,3 GB |

3. **Tabela de contrações** com a didática de pronúncia (item 44).
4. **Lembretes extras** para o usuário decidir (ele pediu sugestões):
   - revisão diária e auditoria semanal (preparar o pacote para o Claude);
   - backup atrasado ou com falha.
5. **Dicas de ouro na conversa** (item 48): decidir as salvaguardas propostas em [03](03-requisitos-do-app.md#conversa). São três: cartão ao lado da conversa, biblioteca de dicas revisadas e áudio real do material local (um "YouGlish local") antes da voz sintética.
6. **Pendentes antigos:** mínimo de material por tema (item 30), importador (item 2), dicionário híbrido, nível CEFR nos itens do conjunto de referência (item 25).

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
