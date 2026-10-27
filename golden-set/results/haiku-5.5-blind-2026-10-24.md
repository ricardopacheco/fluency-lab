# Pontuação: `results/haiku-5.5-blind-2026-10-24.jsonl`

| Métrica | Valor |
|---|---|
| Itens pontuados | 256 (faltando: 0) |
| Precisão (detecção) | 100.0% |
| Cobertura (detecção) | 98.3% |
| F0.5 (detecção) | 0.997 |
| Erros corrigidos certo | 112/116 (96.6%) |
| Correção indevida (frases corretas) | 0/140 (0.0%) |
| Ensinaria algo errado | 2/256 (0.8%) |
| Spans inventados | 0/115 (0.0%) |

**Ensinaria algo errado** = correções indevidas + erros corrigidos para uma frase que não está no gabarito.

## Por tipo de erro

| Tipo | Erros | Achados | Tipo certo |
|---|---|---|---|
| false_friend | 7 | 71% | 57% |
| agreement | 5 | 100% | 100% |
| auxiliary | 4 | 100% | 100% |
| verb_form | 16 | 100% | 100% |
| negation | 3 | 100% | 67% |
| verb_tense | 15 | 100% | 93% |
| preposition | 17 | 100% | 100% |
| structure | 4 | 100% | 75% |
| verb_pattern | 9 | 100% | 100% |
| subject | 2 | 100% | 100% |
| there_be | 2 | 100% | 100% |
| be_have | 3 | 100% | 100% |
| article | 5 | 100% | 100% |
| noun_number | 5 | 100% | 100% |
| pronoun | 3 | 100% | 100% |
| word_order | 5 | 100% | 100% |
| comparison | 3 | 100% | 100% |
| word_choice | 9 | 100% | 89% |

## Por tema e nível (itens resolvidos certo)

| Tema | Itens | Certos |
|---|---|---|
| false_friends | 15 | 87% |
| calques | 15 | 93% |
| present_perfect | 20 | 95% |
| level:core | 235 | 98% |
| present | 21 | 100% |
| past | 22 | 100% |
| level:advanced | 21 | 100% |
| future | 10 | 100% |
| prepositions | 30 | 100% |
| verb_patterns | 17 | 100% |
| modals | 13 | 100% |
| connectors | 10 | 100% |
| articles | 11 | 100% |
| nouns | 8 | 100% |
| pronouns | 7 | 100% |
| word_order | 10 | 100% |
| comparison | 6 | 100% |
| word_choice | 18 | 100% |
| negation | 4 | 100% |
| natural_speech | 8 | 100% |
| advanced_structures | 11 | 100% |

## Erro detectado, mas corrigido para algo fora do gabarito (2)

| ID | Frase | Resposta do modelo | Gabarito |
|---|---|---|---|
| GS-052 | How long time do you work here? | How long do you work here? (word_choice: How long time → How long) | How long have you worked here? |
| GS-144 | Is raining a lot today. | Is it raining a lot today. (subject: Is → Is it) | It's raining a lot today. |

## Erros não detectados (2)

| ID | Frase | Resposta do modelo | Gabarito |
|---|---|---|---|
| GS-208 | I'm going to the library to buy a book. | I'm going to the library to buy a book. | I'm going to the bookstore to buy a book. |
| GS-214 | I have a doubt about the API. | I have a doubt about the API. | I have a question about the API. |
