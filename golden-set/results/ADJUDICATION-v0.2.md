# Adjudicação v0.1 → v0.2 (2026-10-24)

Cada achado foi julgado antes de entrar no gabarito. Os achados vieram de três verificações independentes:

| Verificação | Resultado |
|---|---|
| Avaliações cegas (Opus, Sonnet e Haiku 5.5) | 1 ambiguidade real (Haiku, GS-144) |
| Checagem de uso com fontes (20 questões, pesquisa na web) | 18 rótulos confirmados; 2 itens em que as fontes discordam |
| Auditoria do gabarito (Fable 5.1, esforço máximo) | 0 rótulos errados e 0 regras que ensinam algo falso. Encontrou: ~13 `accepted` estreitos demais, 1 regra generalizada demais, 6 contextos faltando e marcação `stt_risk` inconsistente. |

## Mudanças nos itens existentes

| Item(s) | Achado | Origem | Decisão |
|---|---|---|---|
| GS-144/145, 146/147, 148/149, 150/151 | Sem pontuação, a frase pode ser lida como pergunta | Haiku | `context` deixa claro que é afirmação |
| GS-148 | *We have many people…* também é correto | Fable | Entra em `accepted`, mais `intended_pt` |
| GS-178/179, 182/183 | *his* sem antecedente claro | Fable | `context` |
| GS-052/053, 022/023, 214/215, 232/233 | Outra leitura plausível (horas por dia, presente narrativo, dúvida real, jogo) | Fable | `context` |
| GS-080 (*arrive to*) | Cambridge diz que é erro; Merriam-Webster vê uso crescente | Checagem de uso | `disputed`: fica fora da pontuação, com nota e fontes |
| GS-248 (*If I would have known*) | Guias dizem que é fora do padrão; estudos mostram uso amplo na fala americana | Checagem de uso | `disputed`, com nota e fontes; `accepted` ganha a forma mista com *I'd have* |
| GS-074, 076 | O americano informal omite *on* (*a meeting Monday*) | Fable | Amplia `accepted` |
| GS-096, 112/113, 123, 132, 189, 201, 206, 220, 228 | Correções corretas e mínimas que faltavam (*said to me*, *very good English*, *nowadays*, *needn't*, *should use*…) | Fable | Amplia `corrections` e `accepted` |
| GS-050 | *It has been five years since…* era pontuado como fora do gabarito | Fable | **Corrigido no normalizador** (*'s been* = *has been*), o que resolve todos os casos de uma vez |
| GS-005 | A regra dizia que toda pergunta precisa de *do*, o que é falso com *be* e modais | Fable | Regra reescrita |
| GS-112 | A regra omitia *suggest that I should* | Fable | Regra reescrita |
| GS-132 | Tipo de erro | Fable | `verb_form` → `auxiliary` |
| 22 itens (*'ve/'m/'ll*, -s, artigos, preposições curtas) | `stt_risk` inconsistente | Fable | `stt_risk: true` |
| 20 itens com afirmação de uso | Rastreabilidade | Checagem de uso | `sources` com as URLs |
| 33 itens que são perguntas | Acompanhar a habilidade de perguntar entre os temas | Usuário | Etiqueta `question` |

## Itens novos (57)

- **Erros típicos que faltavam** (sugestões do Fable):
  - objeto omitido: *Yes, I saw.*
  - "estar com": *I'm with a headache*, *I'm with hurry*
  - "há X anos": *has two years*
  - *conhecer* → *met*
  - *funny* → *fun*
  - *for buy* → *to buy*
  - *yet* → *still*, *more* → *anymore*
  - superlativo: *the most important*
  - vocabulário de trabalho: *home office*, *mark a meeting*
  - falsos cognatos: *eventually*, *compromise*, *support*
- **Perguntas** (ideia do usuário, tema novo `questions`):
  - inversão com *be*;
  - pergunta sobre o objeto vs sobre o sujeito (*Who did you call?* / *Who called you?*);
  - modal sem *do*, pergunta negativa, pergunta indireta com *do*;
  - *tag question*, *What does X mean?*, *How do you call…*, *How is your name?*;
  - perguntas de entrevista corretas, como armadilha.

## Sugestões rejeitadas ou ajustadas

| Sugestão | Decisão | Motivo |
|---|---|---|
| *Let me check my agenda* como falso cognato | Não entrou | O uso americano de *agenda* para compromissos varia, então o item seria discutível |
| *The trip was very funny* → *very fun* | Trocada por *The party was funny* → *fun* | Alguns guias contestam *very fun* |
| Adicionar *It has been…* ao `accepted` do GS-050 | Resolvida no normalizador | Corrige a causa, não só o sintoma |

## v0.2.1: depois das avaliações cegas da v0.2

| Item | Achado | Origem | Decisão |
|---|---|---|---|
| GS-257/258 ("Yes, I saw.") | *"Yeah, I saw"* existe na fala informal americana, então o item era discutível | Haiku aceitou; Sonnet hesitou | **Aposentados.** Entra o par GS-314/315: *"Yes, I like."* → *"Yes, I like it."* Mesmo erro típico (objeto omitido), sem ambiguidade. |
| GS-059, 208, 214, 263, 307 | Erros do Haiku | Haiku | O gabarito está certo e foi mantido |

## Ressalva sobre as fontes

Cambridge, Oxford Learner's, Merriam-Webster e Collins bloquearam o acesso direto às páginas (HTTP 403). Nesses casos, os vereditos se basearam nos trechos dessas páginas exibidos pelo buscador. As URLs estão em `sources`, item a item.
