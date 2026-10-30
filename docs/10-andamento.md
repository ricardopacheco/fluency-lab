# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-30.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. Aqui ficam só o estado e o próximo passo. As decisões ficam em [07](07-pontos-em-aberto.md); o histórico, nos commits e nos arquivos de verificação (`verification-*.md`).

## Estado

**Conteúdo `reviewed`:**
- **Lição 1** (`data/content/packs/week-01/`): 100 itens, 25 de cada tipo, depois de quatro verificações, com registro (37 informais e 4 formais) e 35 notas. O status vem do campo `status` de `handwritten.json`, e o build volta a lição para `draft` se encontrar qualquer problema.
- **Contrações** (`data/content/contractions/`): 70 fichas, depois de duas verificações.
- **Regras** (`data/content/rules/`): todas as 135.
- **Regras fixas** (`data/content/linters/`): 92, com 0 falso positivo no conjunto de referência e 0 disparo indevido no Tatoeba (`EVAL.md`).

**Medição dos moldes** (`eval_frames.py`; os três resultados estão em [03](03-requisitos-do-app.md#respostas-pessoais-moldes)):
- **A medida que vale é a da bateria cega nova** (`frame-battery-blind-2.jsonl`), escrita por um agente que não viu os moldes e medida uma vez, sem mexer nos moldes por causa dela:
  - certas (400): 202 aceitas e 198 não reconhecidas, sem falso positivo das regras fixas;
  - erradas (200): 26 pegas por regra fixa, 163 não reconhecidas e 11 aceitas, todas por lacuna aberta e, por isso, mandadas também para a revisão diária. O comando lista as 11.
- **As outras duas baterias servem só de regressão:** `frame-battery.jsonl` foi escrita por quem conhecia os moldes, e `frame-battery-blind.jsonl` já orientou ajustes nos moldes.
- **Para medir de novo depois de mudar os moldes, é preciso uma bateria cega nova.** Quem já viu os erros de uma bateria não escreve mais às cegas.

**Downloads** (em `tmp/downloads/`, fora do git): 961 episódios, conferidos com o manifesto (`data/pipeline/manifest.lock.json`). A licença e os avisos de cada fonte ficam em `data/pipeline/feeds.json`; o detalhe por fonte sai do `catalog status`.
- Os 14 episódios que faltam da BBC não têm página no site e ficam na lista com a nota "falhou".

**Lembretes:** `data/reminders/fluency-lab.ics`, gerado por `python/fluency/reminders/make_ics.py`, para adicionar ao calendário do celular.

**Medição do mês 0:** falta o usuário gravar os 3 monólogos e fazer o EF SET ([02](02-plano-de-estudos.md#medição)).

## Próximos passos, em ordem

1. ~~**Decisões antes de construir o app**~~ e ~~**reorganização do repositório**~~: **feitas** em 2026-10-27, na `main` como `v0.4.0` e `v0.5.0`. As decisões estão no [07](07-pontos-em-aberto.md) (itens 2, 3, 5, 7, 11 a 14, 16, 17, 37, 44, 49 a 53). A reorganização foi verificada antes e depois, com resultados idênticos em tudo: build da lição, validações, as 3 baterias, o conjunto de referência, a varredura completa do Tatoeba e um retrato com hash do núcleo de julgamento.
2. ~~**Sessão de design**~~ (item 13): **feita** em 2026-10-30, na `main` como `v0.6.0`:
   1. ~~escolher a paleta e a fonte~~: **feito** em 2026-10-30 (item 13);
   2. **Design System** a partir dos temas do daisyUI: [publicado](https://claude.ai/artifact/Sbs1XrRtexuETMvRK9yViM) em 2026-10-30 e atualizado com o que surgiu nos esboços, aprovado pelo usuário em 2026-10-30, com tokens nos temas claro e escuro, tipografia, espaçamento e os componentes da [lista de partida](08-construcao-do-app.md#componentes-do-design-system-lista-de-partida);
   3. criar o **Design** com as telas da [lista de partida](08-construcao-do-app.md#telas-e-estados-do-mvp-lista-de-partida-para-a-sessão-de-design), em desktop, tablet e celular, em par e peça por peça, começando por [esboços](https://claude.ai/artifact/FgxuLBo1kpWkBbz7P2DS5Y) de baixa fidelidade, antes de escrever o resto. A ordem do roadmap fica como está, e a tela de Conversa não entra agora (usuário, 2026-10-30). Já esboçados: o drill com todos os estados no celular, o drill em tablet e desktop com a barra lateral (item 58) e, nas três larguras, a tela Today, o menu lateral, Contractions, This week, By item, Flags e Daily review, além de Card audio e das telas de System, no celular e no desktop. Os esboços foram aprovados pelo usuário em 2026-10-30;
   4. **fluxos**: a navegação entre as telas e o drill passo a passo, [no canvas dos esboços](https://claude.ai/artifact/FgxuLBo1kpWkBbz7P2DS5Y), aprovados pelo usuário em 2026-10-30;
   5. ~~guardar as versões aprovadas em `prototyping/`~~: **feito** em 2026-10-30.
3. ~~**Registro nos bons exemplos**~~ (item 56): **feito** em 2026-10-30, na `main` como `v0.7.0`, com a `verification-4`.
4. **Construção do app**, com os agentes especializados. Pendências técnicas levantadas na reorganização:
   - `pyproject` e gerenciador de dependências quando nascer o primeiro serviço Python;
   - transformar o retrato do núcleo de julgamento num teste permanente, que vira o lado Python dos contratos;
   - conferir o sha256 ao baixar de novo (hoje o pipeline grava o novo sem comparar);
   - alinhar a versão do Python (o README diz 3.10+, a máquina usa 3.14 e o exemplo de Docker usa 3.13);
   - os IDs da lição saem da ordem do build (`build_week01.py`). Antes do pacote de conteúdo, guardar o ID no `handwritten.json`, para respeitar as regras 3 a 5 da carga (proposta do agente de Python);
   - sem o CMUdict, a regra do *a/an* se desliga sem aviso; o código deveria parar com erro;
   - a regra fixa LN-SHORT-ANS-CONTRACTION usa o tipo `contraction`, que não existe na taxonomia do conjunto de referência, e nenhum script confere isso;
   - os itens escritos pelo Claude (`frame` e `chunk`) não têm `source.license`, mas o doc 03 diz que cada item guarda a fonte e a licença;
   - no manifesto, a transcrição do episódio não tem checksum, e a entrada do episódio não tem `fetched_at`;
   - a revisão diária fica, por enquanto, como no doc 04: um comando rodado à mão. Rever o melhor caminho ao implementar (usuário, 2026-10-30).
5. **Pré-requisito para estudar com o MVP**, que é só fala (Fase 0 do [README](../README.md#roadmap)): o Dell já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). Falta escolher e configurar o modelo de transcrição, pelo benchmark com as gravações do usuário (`data/golden-set/RECORDING.md`, item 8). O HTTPS local, com certificado próprio, é feito quando o app for testado de fato nos aparelhos (usuário, 2026-10-27); sem ele, o Chrome não libera o microfone. Quando o áudio das fichas for gerado, o usuário ouve os 210 da voz americana antes de eles entrarem.
6. **Depois:**
   - fala conectada (item 60), conteúdo avançado, na branch `content/fala-conectada`, depois do início da construção do app;
   - no dicionário: expressões comuns e *phrasal verbs*, com texto, áudio e exemplos, e uma forma de trazer conteúdo de redes sociais, com cuidado com a licença e a qualidade, porque ele não vem revisado (item 55);
   - lembretes extras e repositório remoto, adiados pelo usuário em 2026-10-27;
   - ao integrar o LLM (Fase 4): uma tarefa para os ajustes e a calibração (prompt, configuração, personas, nível) e para decidir se entram ferramentas (item 12);
   - dicas de ouro na conversa (item 48, Fase 4);
   - pesquisar mais áudio real pronto, para os drills da Fase 2 (usuário, 2026-10-27);
   - definir o critério do estágio 2 do domínio, com semanas de dados reais e flags revisadas;
   - distribuir as até 3h diárias entre os blocos do doc 02, com os dados de uso (item 3);
   - na implementação: a forma exata de medir o tempo praticado por atividade (item 3);
   - mínimo de material por tema (item 30);
   - nível CEFR nos itens do conjunto de referência (item 25).

## Comandos úteis

Sempre da raiz do repositório:

```bash
export PYTHONPATH=python
python3 -m fluency.pipeline.catalog status          # o que está marcado e o que já foi baixado
python3 -m fluency.pipeline.catalog fetch           # baixa o que está marcado (retoma); não rode dois ao mesmo tempo
python3 -m fluency.pipeline.catalog select --only <fonte> --latest N
python3 -B -m fluency.content.build_week01          # monta a lição 1
python3 -B -m fluency.content.eval_frames --battery data/content/packs/week-01/frame-battery-blind-2.jsonl   # moldes (--all lista as não reconhecidas)
python3 -B -m fluency.content.validate_contractions # valida as fichas de contrações e gera o REVIEW.md
python3 -B -m fluency.content.eval_linters --scan 3000000 --report data/content/linters/EVAL.md   # regras fixas (uns 4 min)
python3 -m fluency.reminders.make_ics               # gera o .ics dos lembretes
```
