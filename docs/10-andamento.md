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

1. **Decisões antes de construir o app**, uma por vez, com a documentação atualizada a cada uma:
   1. ~~escopo do MVP~~: **decidido** em 2026-10-27, ponto por ponto (item 49). O MVP não usa LLM;
   2. ~~onde roda a correção sem IA~~: **decidido**, num serviço Python, com o mesmo código do pipeline de conteúdo (item 51);
   3. ~~organização do backend~~: **decidido**, 10 contextos no MVP (e o `Tutor` na Fase 4), *behaviours* com Mox e contratos em JSON (item 14);
   4. ~~como o app carrega o material~~: **decidido**, o repositório é a fonte do material, o app carrega o pacote de conteúdo, e o `data/README.md` documenta os formatos (item 53). Backup e restauração, fáceis, entram no MVP (item 2);
   5. ~~sessão de design~~: **decidido** como fazer: Artifacts do Claude (Design System e Design), com as versões aprovadas em `prototyping/` (item 13). A sessão em si vem depois da reorganização das pastas.

   **As decisões antes de construir o app estão fechadas (2026-10-27).**

   Saíram da lista: a pseudonimização, porque as transcrições saem sem troca de dados (item 50), e a compatibilidade do Tailwind v4 com navegadores antigos, porque o navegador é o Chrome atual (2026-10-27).
2. ~~**Reorganizar o repositório**~~ (item 52): **feito** na branch `chore/estrutura-de-pastas`. Os dados estão em `data/`, o código no pacote `python/fluency/`, os downloads em `tmp/downloads/`, e o CMUdict foi commitado. A verificação antes e depois deu resultados idênticos em tudo: build da lição, validações, as 3 baterias, o conjunto de referência, a varredura completa do Tatoeba e um retrato com hash do núcleo de julgamento.
3. **Sessão de design** (item 13): Design System e Design em Artifacts do Claude, com as versões aprovadas em `prototyping/`.
4. **Construção do app**, com os agentes especializados. Pendências técnicas levantadas na reorganização:
   - `pyproject` e gerenciador de dependências quando nascer o primeiro serviço Python;
   - transformar o retrato do núcleo de julgamento num teste permanente, que vira o lado Python dos contratos;
   - conferir o sha256 ao baixar de novo (hoje o pipeline grava o novo sem comparar);
   - alinhar a versão do Python (o README diz 3.10+, a máquina usa 3.14 e o exemplo de Docker usa 3.13);
   - os IDs da lição saem da ordem do build (`build_week01.py`). Antes do pacote de conteúdo, guardar o ID no `handwritten.json`, para respeitar as regras 3 a 5 da carga (proposta do agente de Python);
   - sem o CMUdict, a regra do *a/an* se desliga sem aviso; o código deveria parar com erro;
   - a regra fixa LN-SHORT-ANS-CONTRACTION usa o tipo `contraction`, que não existe na taxonomia do conjunto de referência, e nenhum script confere isso;
   - os itens escritos pelo Claude (`frame` e `chunk`) não têm `source.license`, mas o doc 03 diz que cada item guarda a fonte e a licença;
   - no manifesto, a transcrição do episódio não tem checksum, e a entrada do episódio não tem `fetched_at`.
5. **Pré-requisito para estudar com o MVP**, que é só fala (Fase 0 do [README](../README.md#roadmap)): o Dell já está pronto para IA e pode entrar no desenvolvimento (usuário, 2026-10-27). Falta escolher e configurar o modelo de transcrição, pelo benchmark com as gravações do usuário (`data/golden-set/RECORDING.md`, item 8). A confirmar: HTTPS local e a CA no PC e no Poco, sem os quais o Chrome não libera o microfone. Quando o áudio das fichas for gerado, o usuário ouve os 210 da voz americana antes de eles entrarem.
6. **Depois:**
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
