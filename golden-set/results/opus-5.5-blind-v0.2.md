# Pontuação: `results/opus-5.5-blind-v0.2.jsonl`

| Métrica | Valor |
|---|---|
| Itens pontuados | 311 (faltando: 0, disputados fora: 2) |
| Ensinaria algo errado | 0/311 (0.0%; IC95% 0%–1%) |
| Deixaria passar um erro | 0/141 (0.0%; IC95% 0%–3%) |
| Erros corrigidos certo | 141/141 (100.0%; IC95% 97%–100%) |
| Correção indevida (frases corretas) | 0/170 (0.0%; IC95% 0%–2%) |
| Precisão (detecção) | 141/141 (100.0%; IC95% 97%–100%) |
| Cobertura (detecção) | 141/141 (100.0%; IC95% 97%–100%) |
| F0.5 (detecção) | 1.000 |
| Spans inventados | 0/143 (0.0%; IC95% 0%–3%) |

- **Ensinaria algo errado** = correções indevidas + erros corrigidos para uma frase que não está no gabarito.
- **Deixaria passar um erro** = frases erradas tratadas como corretas, o que confirma o erro para quem está aprendendo.
- Com ~140 erros, uma diferença de poucos pontos entre duas versões costuma ser ruído: olhe os intervalos.

## Por tipo de erro

| Tipo | Erros | Corrigido certo (item) | Trecho achado | Tipo certo |
|---|---|---|---|---|
| agreement | 6 | 100% | 100% | 100% |
| auxiliary | 10 | 100% | 100% | 90% |
| verb_form | 15 | 100% | 100% | 100% |
| negation | 3 | 100% | 100% | 100% |
| verb_tense | 14 | 100% | 100% | 100% |
| preposition | 16 | 100% | 100% | 100% |
| structure | 6 | 100% | 100% | 67% |
| verb_pattern | 10 | 100% | 100% | 90% |
| subject | 2 | 100% | 100% | 100% |
| there_be | 2 | 100% | 100% | 100% |
| be_have | 4 | 100% | 100% | 100% |
| article | 5 | 100% | 100% | 100% |
| noun_number | 5 | 100% | 100% | 100% |
| pronoun | 4 | 100% | 100% | 100% |
| word_order | 9 | 100% | 100% | 100% |
| comparison | 4 | 100% | 100% | 100% |
| false_friend | 10 | 100% | 100% | 100% |
| word_choice | 17 | 100% | 100% | 88% |

"Trecho achado" depende de o modelo citar o trecho certo; "Corrigido certo" mede o item inteiro.

## Por tema e nível (itens resolvidos certo)

| Tema | Itens | Certos |
|---|---|---|
| present | 21 | 100% |
| level:core | 290 | 100% |
| tag:question | 60 | 100% |
| past | 22 | 100% |
| present_perfect | 20 | 100% |
| level:advanced | 21 | 100% |
| future | 10 | 100% |
| prepositions | 29 | 100% |
| verb_patterns | 19 | 100% |
| modals | 13 | 100% |
| connectors | 10 | 100% |
| calques | 21 | 100% |
| articles | 11 | 100% |
| nouns | 8 | 100% |
| pronouns | 9 | 100% |
| word_order | 10 | 100% |
| comparison | 8 | 100% |
| false_friends | 21 | 100% |
| word_choice | 30 | 100% |
| negation | 4 | 100% |
| natural_speech | 8 | 100% |
| advanced_structures | 10 | 100% |
| questions | 27 | 100% |

## Itens disputados (fora da pontuação; as fontes discordam) (2)

| ID | Frase | Resposta do modelo | Gabarito |
|---|---|---|---|
| GS-080 | I arrived to the office at nine. | I arrived at the office at nine. (preposition: arrived to → arrived at) | I arrived at the office at nine. |
| GS-248 | If I would have known, I would have told you. | If I had known, I would have told you. (verb_tense: would have known → had known) | If I had known, I would have told you. |
