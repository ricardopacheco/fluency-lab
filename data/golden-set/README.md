# Conjunto de referência (golden set) · v0.2

São **313 frases faladas** com gabarito: **143 com erro** e **170 corretas**. Servem para medir quem corrige o seu inglês antes de confiar nele: a IA local, a transcrição e o próprio Claude. O motivo está em [docs/04](../docs/04-revisao-e-confianca.md).

## Para que serve

1. **Medir o corretor** (LLM local ou Claude): quantos erros ele pega e quantas vezes "corrige" o que estava certo.
2. **Medir a transcrição:** se ela mantém os seus erros ou os corrige sem avisar. Para isso você grava as frases do [RECORDING.md](RECORDING.md) na tela `/benchmark` do app.
3. **Escolher modelos:** comparar candidatos com os mesmos números.

## Como foi desenhado

- **Pares mínimos.** Quase toda frase com erro tem a versão correta como par (`pair`). Assim, na mesma estrutura, medimos tanto os erros que passam quanto as correções indevidas.
- **Armadilhas.** Há frases corretas que os modelos costumam "corrigir":
  - inglês americano com *already* e *just* no passado simples;
  - inglês britânico, como *at the weekend*;
  - construções aceitas nas duas variedades: *help me to fix*, *Who did you talk to?*, singular *they*.
- **Contexto e intenção.** Falsos cognatos e tempos verbais dependem do que você quis dizer. Por isso alguns itens trazem `context` (a situação) e `intended_pt` (o que você quis dizer em português).
- **Erros típicos de brasileiro** como foco (ver [docs/02](../docs/02-plano-de-estudos.md#erros-típicos-de-brasileiro-alvos-permanentes)).
- **Perguntas** têm um tema próprio (`questions`) e uma etiqueta (`question`) que acompanha a habilidade de perguntar em todos os temas.
- **Itens disputados.** Quando fontes de referência discordam, o item continua no conjunto com `disputed`, nota e fontes, mas fica fora da pontuação principal.

## Política de rótulos

- **Alvo:** inglês americano padrão. O britânico padrão também é correto.
- **Informal mas padrão** (*I'm good*, *should've*) é correto. **Fora do padrão** (*If I would have known*) é erro, com uma nota quando for comum na fala.
- **Correção mínima:** muda só o que está errado.
- **Itens discutíveis ficam de fora.** Exemplo: "so that" indicando resultado saiu, porque é aceito em registro formal.

## Arquivos

| Arquivo | O que é | Editar à mão? |
|---|---|---|
| `items.jsonl` | Gabarito, uma frase por linha | **Sim** (fonte da verdade) |
| `taxonomy.json` | Tipos de erro, temas, níveis e variedades | **Sim** |
| `REVIEW.md` | Tabela para revisão humana | Não (gerado) |
| `RECORDING.md` | Roteiro de gravação (119 frases) | Não (gerado) |
| `inputs.jsonl` | Entradas sem gabarito, em ordem embaralhada | Não (gerado) |
| `inputs-batch-a.jsonl`, `inputs-batch-b.jsonl` | Entradas em dois lotes, sem os dois membros de um par no mesmo lote | Não (gerado) |
| `prompts/correction-task.md` | Instruções da tarefa para os modelos | Não (gerado) |
| `python/fluency/golden_set/` (fora desta pasta) | Validar, gerar e pontuar | — |
| `elixir/priv/benchmark.jsonl` (fora desta pasta) | As frases do `RECORDING.md`, com o ID e o texto, para a tela `/benchmark` | Não (gerado) |
| `results/` | Respostas e relatórios de cada avaliação | — |

## Formato de um item

```json
{"id": "GS-044", "text": "I work here since 2020.",
 "context": "You started working at this company in 2020 and you still work there.",
 "theme": "present_perfect",
 "errors": [{"type": "verb_tense", "span": "I work",
             "corrections": ["I've worked", "I've been working", "I have worked", "I have been working"],
             "rule": "Use the present perfect (have + past participle) for something that started in the past and is still true, with since/for."}],
 "accepted": ["I've worked here since 2020.", "I've been working here since 2020."],
 "pair": "GS-045", "stt_risk": true}
```

| Campo | Obrigatório | Significado |
|---|---|---|
| `id` | sim | `GS-000` |
| `text` | sim | O que foi dito |
| `theme` | sim | Tema, ligado aos alvos semanais (`taxonomy.json`) |
| `accepted` | sim | Frases aceitas como certas. Numa frase correta, inclui ela mesma. |
| `errors` | não | Um item por erro: `type`, `span` (trecho exato), `corrections` (substitutos aceitos para o trecho) e `rule` (regra curta, em inglês) |
| `context` | não | Situação, em inglês |
| `intended_pt` | não | O que você quis dizer, em português |
| `level` | não | `core` (padrão) ou `advanced` |
| `tags` | não | Etiquetas que atravessam os temas, hoje só `question` |
| `disputed` | não | `true` quando as fontes discordam. Exige `notes` e `sources`. O item fica fora da pontuação principal. |
| `sources` | não | URLs que sustentam o rótulo |
| `pair` | não | ID da versão com erro ou da versão correta |
| `stt_risk` | não | `true` quando o erro é sutil no som (-s, -ed, artigos, auxiliares) e a transcrição tende a "corrigir" |
| `variety` | não | `both` (padrão), `us` ou `uk` |
| `notes` | não | Observação |

Quando falta uma palavra, o `span` é a palavra vizinha e a correção inclui a palavra que faltava: `"developer"` → `"a developer"`.

## Como usar

Os scripts não têm dependências: basta Python 3.14, só com a biblioteca padrão. Rode da raiz do repositório:

```bash
PYTHONPATH=python python3 -B -m fluency.golden_set.validate    # valida e mostra estatísticas
PYTHONPATH=python python3 -B -m fluency.golden_set.render      # regenera os arquivos derivados
PYTHONPATH=python python3 -B -m fluency.golden_set.score data/golden-set/results/<respostas>.jsonl --report data/golden-set/results/<relatorio>.md
PYTHONPATH=python python3 -B -m fluency.golden_set.score_stt data/golden-set/results/<transcricoes>.jsonl --report data/golden-set/results/<relatorio>.md
```

Com Docker:

```bash
docker run --rm -v "$PWD":/w -w /w -e PYTHONPATH=python python:3.14-slim python -m fluency.golden_set.validate
```

Todas as proporções vêm com intervalo de confiança de 95% (Wilson). Com ~140 erros, diferenças de poucos pontos entre versões costumam ser ruído.

### Regras de uso

- **Nunca use itens do conjunto como exemplos (few-shot) num prompt.** Isso contamina a medição; os exemplos vêm de outra fonte.
- **IDs nunca são reaproveitados.** Um item aposentado sai do arquivo e o ID dele não volta.

### Avaliar um corretor

1. Envie o [prompt](prompts/correction-task.md) e **uma frase por vez** de `inputs.jsonl`, como vai acontecer no app. Se o avaliador lê o arquivo inteiro de uma vez, rode os dois lotes **separadamente**, porque ver o par entrega a resposta.
2. Junte as respostas num JSONL, no formato descrito no prompt.
3. Pontue com `score.py`.

### Avaliar a transcrição

1. Grave as frases do [RECORDING.md](RECORDING.md) na tela `/benchmark` do app, que guarda cada uma em FLAC no S3 local, em `benchmark/<ID>/<sha256 do texto>.flac` ([docs/08](../../docs/08-construcao-do-app.md#o-roteiro-do-benchmark)).
2. Transcreva com cada modelo e salve um JSONL com `{"id", "model", "transcript"}`.
3. Pontue com `score_stt.py`.

## Métricas

| Métrica | O que mede |
|---|---|
| **Ensinaria algo errado** | **A métrica principal.** Correções indevidas mais erros corrigidos para uma forma fora do gabarito. Mede o quanto o modelo põe em risco o "aprender certo de primeira". |
| **Deixaria passar um erro** | Frases erradas tratadas como corretas. Isso também é perigoso: confirma o erro para quem está aprendendo. |
| Precisão (detecção) | Das frases que o modelo marcou como erradas, quantas tinham erro mesmo |
| Cobertura (detecção) | Dos erros que existem, quantos ele pegou |
| F0.5 | Combina precisão e cobertura, com mais peso na precisão: corrigir o que está certo é pior do que deixar passar |
| Erros corrigidos certo | Detectou o erro e a frase corrigida está em `accepted` |
| Correção indevida | Frases corretas tratadas como erradas ou reescritas |
| Spans inventados | Trechos citados pelo modelo que não existem na frase |
| Transcrição | Erro mantido (transcrição literal), erro "corrigido" (transcreveu a versão certa) e WER (taxa de erro por palavra) |

## Limites conhecidos (v0.2)

- **Sem revisão de um falante nativo.** O gabarito foi escrito pelo Claude, auditado pelo Fable 5.1 e checado contra fontes nos pontos de uso. Os modelos podem compartilhar pontos cegos (ver [results/ADJUDICATION-v0.2.md](results/ADJUDICATION-v0.2.md)).
- **Poucos itens em alguns tipos de erro:** `subject` e `there_be` têm 2 cada.
- **`accepted` pode não listar todas as formas corretas.** Uma "correção fora do gabarito" pode ser válida. Nesse caso, ela é revisada no julgamento das divergências e `accepted` é ampliado.
- **Pronúncia não entra aqui.** Ela terá outro teste, com áudio.
- **Frases limpas não são saída de transcrição.** Itens com maiúsculas e pontuação não se parecem com o que o reconhecimento de fala devolve (minúsculas, hesitações, repetições). Próximos passos ([revisão crítica](../docs/09-revisao-critica-2026-10-24.md#5-conjunto-de-referência)):
  - uma variante ruidosa;
  - a cadeia completa (gravação → transcrição → corretor);
  - pontuar com e sem `context`/`intended_pt`, porque a conversa livre não terá esses campos;
  - separar os itens em desenvolvimento e teste, por par;
  - repesar os tipos de erro com um mês dos seus erros reais;
  - ≥40 itens de pergunta;
  - itens com vários turnos.

## Como adicionar itens

1. Edite `items.jsonl`, usando o próximo ID livre.
2. Rode `validate.py` (precisa dar 0 erros) e depois `render.py`.
3. Faça o commit e registre a versão no changelog abaixo.

## Changelog

- **0.2.1** (2026-10-24): GS-257/258 foram aposentados por serem discutíveis e substituídos por GS-314/315. IDs nunca são reaproveitados. Os pontuadores ganharam intervalo de confiança, a métrica "deixaria passar um erro", acerto por tipo medido no item inteiro e, no teste de transcrição, análise só no trecho do erro.
- **0.2** (2026-10-24): 313 itens. Entram o tema `questions`, a etiqueta `question`, os itens disputados e as fontes. `accepted` foi ampliado, contextos que desfazem ambiguidades foram adicionados e o normalizador agora trata *'s been*. Detalhes em [results/ADJUDICATION-v0.2.md](results/ADJUDICATION-v0.2.md).
- **0.1** (2026-10-24): 256 itens, 18 tipos de erro e 19 temas.
