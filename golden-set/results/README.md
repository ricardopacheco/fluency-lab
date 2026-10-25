# Resultados das avaliações

Cada avaliação gera:
- um arquivo de respostas: `<modelo>-<modo>-<data>.jsonl`, mais os lotes `-a`/`-b` quando roda em lote;
- um relatório: `.md`, gerado por `scripts/score.py`.

**Avaliação cega** significa que o modelo só viu o prompt e as entradas, nunca o gabarito. Cada lote tem só um membro de cada par.

## v0.1: 256 itens (2026-10-24)

| Modelo | Precisão | Cobertura | Erros corrigidos certo | Correção indevida | Ensinaria algo errado |
|---|---|---|---|---|---|
| Opus 5.5 | 100% | 100% | 116/116 | 0/140 | 0/256 |
| Sonnet 5.5 | 100% | 100% | 116/116 | 0/140 | 0/256 |
| Haiku 5.5 | 100% | 98,3% | 112/116 | 0/140 | 2/256 |

**Como ler esses números:**
- **Os 100% de Opus e Sonnet não provam que o gabarito está certo.** Modelos da mesma família tendem a compartilhar pontos cegos. Os 100% mostram que o gabarito é consistente, não que é verdadeiro. Por isso vieram depois uma auditoria do gabarito e uma checagem de uso com fontes (ver [ADJUDICATION-v0.2.md](ADJUDICATION-v0.2.md)).
- **Os erros do Haiku:**
  - **GS-208, GS-214 e GS-052:** o Haiku ignorou a intenção em português ou mudou o sentido da frase. O gabarito está certo nesses três.
  - **GS-144, "Is raining a lot today.":** o Haiku leu a frase como pergunta. Como a pontuação é ignorada na fala, essa leitura é legítima. **Esse erro revelou uma ambiguidade no gabarito**, corrigida na v0.2 com `context`.
- **O teste é fácil para modelos grandes.** Ele foi feito para medir o modelo local pequeno (~4B), em que se esperam muito mais erros.
- **Lição de processo:** os agentes relataram contagens erradas sobre os próprios arquivos (o Sonnet disse 62/63 com erro; os arquivos tinham 61/55). Os números devem vir sempre dos arquivos, nunca do relato.
