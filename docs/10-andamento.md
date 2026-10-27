# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-10-27.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. Aqui ficam só o estado e o próximo passo. As decisões ficam em [07](07-pontos-em-aberto.md); o histórico, nos commits e nos arquivos de verificação (`verification-*.md`).

## Estado

**Conteúdo `reviewed`:**
- **Lição 1** (`data/content/packs/week-01/`): 100 itens, 25 de cada tipo, depois de três verificações. O status vem do campo `status` de `handwritten.json`, e o build volta a lição para `draft` se encontrar qualquer problema.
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
2. **Sessão de design** (item 13), marcada pelo usuário para 2026-10-28, na branch `design/prototipos-mvp` (já criada):
   1. carregar as instruções dos Artifacts (`quickstart`) e criar o **Design System** a partir dos temas do daisyUI: tokens nos temas claro e escuro, tipografia, espaçamento e os componentes da [lista de partida](08-construcao-do-app.md#componentes-do-design-system-lista-de-partida);
   2. criar o **Design** com as telas da [lista de partida](08-construcao-do-app.md#telas-e-estados-do-mvp-lista-de-partida-para-a-sessão-de-design), no celular (Poco) e no computador (PC);
   3. desenhar os **fluxos**: a navegação entre as telas e o drill passo a passo, com todos os estados;
   4. guardar as versões aprovadas em `prototyping/`.

   Para começar, perguntar ao usuário: as telas de referência (tamanho do Poco e do monitor do PC), preferências visuais (cores, fontes, apps de que gosta) e o nome que aparece na interface (o "Fluency Lab" é provisório).
3. **Construção do app**, com os agentes especializados. Pendências técnicas levantadas na reorganização:
   - `pyproject` e gerenciador de dependências quando nascer o primeiro serviço Python;
   - transformar o retrato do núcleo de julgamento num teste permanente, que vira o lado Python dos contratos;
   - conferir o sha256 ao baixar de novo (hoje o pipeline grava o novo sem comparar);
   - alinhar a versão do Python (o README diz 3.10+, a máquina usa 3.14 e o exemplo de Docker usa 3.13);
   - os IDs da lição saem da ordem do build (`build_week01.py`). Antes do pacote de conteúdo, guardar o ID no `handwritten.json`, para respeitar as regras 3 a 5 da carga (proposta do agente de Python);
   - sem o CMUdict, a regra do *a/an* se desliga sem aviso; o código deveria parar com erro;
   - a regra fixa LN-SHORT-ANS-CONTRACTION usa o tipo `contraction`, que não existe na taxonomia do conjunto de referência, e nenhum script confere isso;
   - os itens escritos pelo Claude (`frame` e `chunk`) não têm `source.license`, mas o doc 03 diz que cada item guarda a fonte e a licença;
   - no manifesto, a transcrição do episódio não tem checksum, e a entrada do episódio não tem `fetched_at`.
4. **Pré-requisito para estudar com o MVP**, que é só fala (Fase 0 do [README](../README.md#roadmap)): o Dell já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). Falta escolher e configurar o modelo de transcrição, pelo benchmark com as gravações do usuário (`data/golden-set/RECORDING.md`, item 8). O HTTPS local, com certificado próprio, é feito quando o app for testado de fato nos aparelhos (usuário, 2026-10-27); sem ele, o Chrome não libera o microfone. Quando o áudio das fichas for gerado, o usuário ouve os 210 da voz americana antes de eles entrarem.
5. **Depois:**
   - lembretes extras e repositório remoto, adiados pelo usuário em 2026-10-27;
   - ao integrar o LLM (Fase 4): uma tarefa para os ajustes e a calibração (prompt, configuração, personas, nível) e para decidir se entram ferramentas (item 12);
   - dicas de ouro na conversa (item 48, Fase 4);
   - pesquisar mais áudio real pronto, para os drills da Fase 2 (usuário, 2026-10-27);
   - definir o critério do estágio 2 do domínio, com semanas de dados reais e flags revisadas;
   - distribuir as até 3h diárias entre os blocos do doc 02, com os dados de uso (item 3);
   - na implementação: a forma exata de medir o tempo praticado por atividade (item 3);
   - mínimo de material por tema (item 30);
   - nível CEFR nos itens do conjunto de referência (item 25);
   - dicionário híbrido.

## Perguntas em aberto para o usuário

- O que era o "dicionário híbrido"? Ele está em "Depois", sem definição em nenhum doc nem no histórico do git (entrou em 2026-10-25 como "pendente antigo"). Duas leituras, deduzidas do contexto pelo Claude: (a) o dicionário pessoal da pseudonimização, com cadastro manual e detecção automática, que perdeu o sentido com o item 50; (b) um dicionário de palavras no app (significado, IPA americano e britânico, áudio) montado com as fontes livres já baixadas (CMUdict, ipa-dict, Britfone, kaikki/Wiktionary).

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
