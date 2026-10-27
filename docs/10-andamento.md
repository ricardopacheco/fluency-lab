# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-25.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. As decisões ficam em [07](07-pontos-em-aberto.md); aqui fica só o estado e o próximo passo.

## Estado

**Lição 1** (`content/packs/week-01/`):
- `items.jsonl` e `REVIEW.md`: a versão que o Fable verificou. É rascunho, ainda sem as correções.
- `verification-1.md`: o relatório da verificação. São 34 itens ok, 65 com correção e 1 para remover.
- `frame-battery.jsonl`: 373 respostas certas e 179 erradas, para testar os moldes.
- `handwritten.json` tem a lista `cue_pt_exclude`, com 7 frases recusadas na revisão e o motivo de cada uma.
- `content/scripts/build_week01.py` já usa 80% A1–A2 e 20% B1 e respeita a lista de exclusão, mas **ainda não foi rodado** com ela. Na prévia, os novos itens B1 foram:
  - *Eu quero comprar uma casa neste bairro.*
  - *Preciso de sua autorização antes de sair do trabalho cedo.* Precisa aceitar também *permission*.
  - *Você tem uma irmã gêmea?* Precisa aceitar também *Have you got a twin sister?*
  - *Eu raramente como carne.*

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

1. **Discutir os moldes** (item 47 de [07](07-pontos-em-aberto.md)). O resumo para a conversa está abaixo.
2. **Aplicar as correções da verificação 1:**
   1. Comparador: OK = okay e % = percent (item 43). Regras fixas antes dos moldes, se forem aprovadas no passo 1.
   2. Português → inglês: um mecanismo `cue_pt_fix` em `handwritten.json` (respostas a somar e a tirar, por frase em português), com as mudanças da tabela.
   3. Transformações: gerar automaticamente a variante *Right now…* no passo `now`; aceitar *their jobs* no W01-040.
   4. Frases-ponte: somar as alternativas da tabela, com *I'd* e *I would*, *OK* e *100 percent*.
   5. Moldes: conforme a decisão do passo 1.
   6. Rodar o build, conferir e mandar para a 2ª verificação os itens novos ou alterados. Isso inclui os 4 itens B1 e as 2 frases que substituem W01-005 e W01-006.
3. **Fontes novas** (item 46): escrever o adaptador de transcrição de cada uma e marcar a seleção inicial. Os detalhes estão em `pipeline/candidates-2026-10-25.md`.

   | Fonte | Transcrição | Seleção inicial |
   |---|---|---|
   | Signals and Threads | slug do título, ou link na descrição do RSS | 29 episódios, ~1,9 GB |
   | Short Wave | `npr.org/transcripts/<id>`, com o id tirado do link | 100 mais recentes, ~1,2 GB |
   | Elixir Wizards | tag `podcast:transcript` (.txt) no RSS | ~60 mais recentes com transcrição, ~3,6 GB |
   | The Joy of Why | slug + `-AAAAMMDD` | 30 mais recentes, ~2,3 GB |

4. **Tabela de contrações** com a didática de pronúncia (item 44).
5. **Lembretes extras** para o usuário decidir (ele pediu sugestões):
   - revisão diária e auditoria semanal (preparar o pacote para o Claude);
   - backup atrasado ou com falha.
6. **Dicas de ouro na conversa** (item 48): decidir as salvaguardas propostas em [03](03-requisitos-do-app.md#conversa). São três: cartão ao lado da conversa, biblioteca de dicas revisadas e áudio real do material local (um "YouGlish local") antes da voz sintética.
7. **Pendentes antigos:** mínimo de material por tema (item 30), importador (item 2), dicionário híbrido, nível CEFR nos itens do conjunto de referência (item 25).

## Para a discussão dos moldes (item 47)

**O que é um molde:** o padrão que uma resposta pessoal precisa seguir, porque cada pessoa responde diferente. Exemplo para *What's the weather like today?*: `It's [very ]{ADJ}.`, em que `{ADJ}` é uma lacuna.

**O problema hoje:** as lacunas são abertas e aceitam qualquer palavra. Por isso:
- passam erros típicos de brasileiro: *It's very heat*, *I speak a little of English*, *I usually go in the beach*, *I'm an developer*;
- o resto do molde é rígido demais, então muitas respostas certas são recusadas (*It's pretty cold*, *Not really*, *I'm fully remote*).

Na bateria de teste, os moldes atuais recusam 226 de 373 respostas certas e aceitam 51 de 179 erradas.

**A proposta do Fable:**
1. **Listas fechadas** no lugar das lacunas abertas. Exemplo: `{WEATHER}` = cold, hot, warm, chilly, sunny, rainy… Assim *It's very heat* é recusado, porque *heat* não está na lista de clima.
2. **Regras fixas antes de comparar.** Se uma regra fixa disparar, a resposta está errada, e o feedback já diz qual regra (*I have 38 years* → R-BE-AGE).

Resultado na bateria: 1 resposta certa recusada e 5 erradas aceitas, todas do tipo *developer backend*. O valor exato dos moldes e das listas está nos apêndices A e B de `verification-1.md`.

**O custo:** uma resposta certa com uma palavra fora da lista é recusada (por exemplo, *It's balmy*).

**Proposta do Claude para esse custo, a discutir:** três resultados em vez de dois.
- **Certo.**
- **Errado:** uma regra fixa disparou, ou a resposta é um erro conhecido.
- **Não reconhecido:** não bate com nenhum molde e nenhuma regra disparou. Não conta como erro. Vai para a revisão (IA local agora, Claude na revisão diária), e, se a resposta estiver certa, a palavra entra na lista.

**Perguntas para decidir:**
1. Listas fechadas?
2. O resultado "não reconhecido": quanto vale na pontuação? Ou não conta?
3. Regras fixas antes dos moldes?
4. Uma regra fixa nova para *developer backend* / *engineer software*?

## Comandos úteis

```bash
python3 pipeline/catalog.py status                  # o que está marcado e o que já foi baixado
python3 pipeline/catalog.py fetch                   # baixa o que está marcado (retoma)
python3 pipeline/catalog.py select --only <fonte> --latest N
python3 -B content/scripts/build_week01.py          # monta a lição 1
python3 reminders/make_ics.py                       # gera o .ics dos lembretes
```
