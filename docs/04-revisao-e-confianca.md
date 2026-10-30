# 04 — Revisão e confiança

## O problema

O erro pode surgir em três pontos:

1. **No ouvido.** A transcrição ouve errado ou "corrige" você sem avisar.
   - Num estudo de 2024 ([ACL, fala de crianças aprendendo inglês](https://arxiv.org/html/2406.03235)), o Whisper-Large manteve 67% dos erros mais frequentes. Um modelo CTC comum manteve 72%, e um CTC **treinado com fala de aprendizes** manteve 83%. Por outra métrica do mesmo estudo, o CTC comum e o Whisper-Large-v3 praticamente empatam.
   - Conclusão: a vantagem do CTC é uma **hipótese a testar com a sua voz** (roteiro de gravação do conjunto de referência), não um fato.
   - Nenhuma IA de texto conserta isso, porque nenhuma delas ouve o áudio.
2. **No julgamento.** Um LLM pequeno corrige demais ou inventa regras.
3. **No conteúdo.** Frases geradas que soam pouco naturais. É o pior caso para quem quer aprender certo de primeira.

O Claude também erra, só que menos. Os pontos fracos dele:
- **Correto versus natural:** pode "corrigir" algo que já estava certo.
- **Variação entre americano e britânico e linguagem informal.**
- **Não ouve o áudio:** se a transcrição está errada, a revisão também sai errada.

Por isso a confiança vem do desenho e da medição, não de acreditar em uma IA.

## As 4 camadas

### 1. Tirar a IA do caminho sempre que possível

Inclui as **regras fixas, sem IA**, que pegam erros clássicos antes do LLM, e a **biblioteca de regras revisada**. As explicações nunca são geradas ao vivo. Detalhes em [03](03-requisitos-do-app.md#regras-biblioteca-revisada-e-regras-fixas).

Nos drills, as respostas aceitas são preparadas e validadas **antes**. A correção na hora vira uma comparação entre o que você disse e a lista de respostas aceitas (ou os moldes, na pergunta pessoal), sem nenhuma IA julgando naquele momento.

```
Pista:    She / work here / since 2020
Aceitas:  She has worked here since 2020. | She's worked here since 2020.
          She has been working here since 2020. | She's been working here since 2020.
Resposta: "She works here since 2020"
  → regra fixa: R-PP-SINCE-FOR
  → dica:  since/for + still true → have + past participle
  → regra: Use the present perfect (have/has + past participle) for a situation that started
           in the past and is still true now, often with since or for: I've worked here since 2020.
```

As explicações de regra são escritas uma vez para cada ponto de gramática e revisadas. A dica é o resumo da regra ([03](03-requisitos-do-app.md#fluxo-de-correção)).

Contra o erro no ouvido, dois modelos transcrevem o mesmo áudio e as duas transcrições são julgadas. Se os resultados divergem, o app pede para repetir em vez de adivinhar ([03](03-requisitos-do-app.md#ouvinte-exigente)).

### 2. IA local na conversa: salvaguardas nas correções

O LLM conversa naturalmente, como uma pessoa, e é calibrado aos poucos ([03](03-requisitos-do-app.md#conversa)). As salvaguardas valem para quando ele corrige você:

- Cada correção é marcada como **provisória**.
- A correção precisa citar as palavras exatas que você disse, e o app confere se elas estão mesmo na transcrição.
- Os tipos de erro vêm de uma lista fixa: tempo verbal, preposição, artigo, -s, ordem das palavras, entre outros.
- Se as duas transcrições discordarem, o app pergunta *"did you say X or Y?"* ou pede para repetir, em vez de corrigir.

### 3. Claude como auditor, fora do app

- O app funciona 100% offline.
- A revisão é um comando no Claude Code, coberto pela assinatura, sem API.
- Vai **só texto**, nunca áudio, e só quando você roda o comando.

### 4. Você decide no final

- Cada correção tem dois botões:
  - **"Ouvir minha gravação":** o áudio é local, e só você consegue conferir de ouvido.
  - **"Contestar":** o item vai com prioridade para a próxima revisão diária; só passa para a auditoria semanal se estourar o teto do pacote (decisão do usuário, 2026-10-27).
- Correções contestadas não entram nas métricas até serem resolvidas.

## Revisão diária e auditoria semanal

| | Revisão diária | Auditoria semanal |
|---|---|---|
| Quando | No fim do dia ou na manhã seguinte | Domingo |
| Seu tempo | ~5 min (um comando) | ~20 a 30 min |
| Entrada | Sessões do dia, em texto | A semana inteira e as métricas |
| O que o Claude faz | Ver lista abaixo | Ver lista abaixo |
| Saída | `revisao-AAAA-MM-DD.json` com os resultados das tentativas, aplicado pelo app; e as mudanças de conteúdo (formas novas, ajuste ou troca de item), feitas no repositório em par, que entram no próximo pacote de conteúdo ([03](03-requisitos-do-app.md#conteúdo)) | Relatório da semana, alvos e conteúdo da semana |

O que o Claude faz na **revisão diária**:
- Confirma ou rejeita as correções provisórias.
- Confirma os erros que só a revisão vê (respostas não reconhecidas ou certas só por lacuna aberta que estavam erradas e, na Fase 4, os erros da conversa). Eles entram nos "erros de ontem", que o app calcula.
- Na conversa (Fase 4): valida as frases e as dicas novas que a IA local escreveu.
- Vê as marcas internas das novas tentativas que não deram para julgar ([03](03-requisitos-do-app.md#fluxo-de-correção)), mede essas falhas pelos contadores e propõe a solução, decidida em par.
- Nos itens não entendidos depois dos pedidos de repetição, tenta achar onde foi o problema pelas transcrições e sugere soluções: ajustar ou melhorar o item, ou trocá-lo por outro semelhante. A decisão é em par.

O que o Claude faz na **auditoria semanal**:
- Aponta tendências e erros recorrentes.
- Mede o quanto a IA local concorda com a revisão, que é a precisão dela.
- Escolhe os alvos da semana seguinte e ajusta o plano.
- Roda de novo o conjunto de referência se o modelo local tiver mudado.

As duas não se sobrepõem:
- A diária fecha o ciclo rápido: o erro corrigido volta no dia seguinte, antes de virar hábito.
- A semanal olha o todo.

Se você pular a revisão diária, nada quebra. Os itens esperam na fila e a auditoria cobre.

**Preferência do usuário: revisão diária**, para aprender rápido. Comandos a criar no Claude Code: `/revisao-diaria` e `/auditoria-semanal`.

### Pacote econômico

A revisão roda por conversa no Claude Code, coberta pela assinatura (plano 5x). Créditos de API ficam como alternativa, não como padrão, por privacidade e por consumo. Como o app é para uso exaustivo, o pacote diário leva **só o que precisa de revisão**:

| Entra no pacote | Não entra |
|---|---|
| Correções provisórias da conversa livre | Os demais drills: o resultado já é determinístico |
| Drills: respostas não reconhecidas, respostas certas só por lacuna aberta, conflitos entre regra fixa e molde ([03](03-requisitos-do-app.md#comparação-das-respostas)) e itens não entendidos depois dos pedidos de repetição, com as transcrições ([03](03-requisitos-do-app.md#ouvinte-exigente)) | |
| Divergências entre as regras fixas, o LLM e as duas transcrições | Tentativas repetidas iguais: viram uma entrada só |
| Itens que você contestou | Áudio, nunca |
| Na conversa (Fase 4): frases e dicas novas escritas pela IA local | |
| Uma amostra pequena (~5%) das correções "confiantes", para medir a IA local | |

- **Erros repetidos são agrupados.** O mesmo padrão vira uma entrada com contagem e até 3 exemplos.
- **O tamanho do pacote tem um teto diário configurável.** Se passar do teto, o resto vai para a auditoria semanal.

## O que sai da rede

- Do que é seu, só sai texto (as transcrições), e só quando você roda o comando.
- Os seus áudios nunca saem: nenhuma IA externa os ouve, nem o Claude nem os agentes dele. O áudio gerado pela IA local e o áudio do conteúdo podem ser ouvidos por uma IA externa.
- **Sem pseudonimização** (decisão do usuário, 2026-10-27): as transcrições saem como você falou, sem troca de dados pessoais por falsos.
- Antes de sair, uma tela de prévia mostra exatamente o que vai.

## Conjunto de referência (golden set)

- Erros típicos de brasileiro misturados com frases corretas e as variações aceitas de cada uma (a contagem está no status, abaixo).
- Rótulos que dependem de uso ou de variedade são conferidos em dicionários e guias de uso, com as fontes registradas item a item em `sources`. Os demais seguem a gramática padrão e passaram por auditoria de outro modelo.
- **Para que serve:**
  - Medir a IA local. A precisão diz quantas correções dela estavam certas, e a cobertura diz quantos erros ela pegou.
  - Escolher o modelo local.
  - Medir o Claude também, com uma ressalva: o gabarito foi escrito pelo próprio Claude, então concordar com ele prova consistência, não verdade.
- **Para testar a transcrição:** você grava as frases com os erros de propósito, e vemos qual modelo mantém o erro na transcrição.
- **Status:** a v0.2 está pronta em [`data/golden-set/`](../data/golden-set/README.md), com 313 frases (143 com erro e 170 corretas). Ela foi auditada e checada contra fontes ([adjudicação](../data/golden-set/results/ADJUDICATION-v0.2.md)).
