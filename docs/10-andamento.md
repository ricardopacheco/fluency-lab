# 10 — Andamento (onde paramos)

**Atualizado em:** 2026-12-01.

Ao retomar, comece por aqui. Ao encerrar uma sessão, atualize este arquivo. Aqui ficam só o estado e o próximo passo. As decisões ficam em [07](07-pontos-em-aberto.md); o histórico, nos commits e nos arquivos de verificação (`verification-*.md`).

## Retomada numa máquina nova

O PC de desenvolvimento vai ser formatado (usuário, 2026-12-01). Tudo o que o projeto precisa está no git; o resto é refeito pelo "Desenvolvimento" do [README](../README.md#desenvolvimento).

- **Não foi guardado, por decisão do usuário (2026-12-01):** os downloads (`tmp/downloads/`, uns 30 GB), que são baixados de novo, e o `.ai-jail`.
- **Refeito pelo setup:** o `.env`, a partir do `.env.example`; as ferramentas em `tmp/mise`; o pacote em `tmp/packs/`; e os bancos de desenvolvimento em `storage/`, que só tinham dados de teste.
- **O remoto privado** foi criado pelo usuário em 2026-12-01, com a `main` e a `feat/voz-no-drill`. O Claude não o alcança, porque o `git` do `bin/mise-local` roda sem as chaves SSH do usuário: quem envia e baixa é o usuário.
- **Ao retomar:**
  1. clonar o repositório privado e ir para a branch do trabalho em aberto (`git switch feat/voz-no-drill`);
  2. seguir o "Desenvolvimento" do README, do passo 1 ao 4;
  3. **fazer a tarefa prioritária abaixo,** antes do passo 5;
  4. seguir o README, passos 5 e 6, e depois o [roteiro de testes](11-roteiro-de-testes.md), seção 1. Só então escolher o que fazer da seção 2.
- **Tarefa prioritária: o manifesto depois do download refeito** (usuário, 2026-12-01). Ela vem antes do passo 5, porque o `make_pack` recusa a árvore suja.
  - **O que foi conferido em 2026-12-01,** num clone limpo em `/tmp/claude-1000`, com os passos 1 a 6 do README, sem o `overmind start` e sem o Docker:
    - tudo passou, com os comandos de Python por `bin/mise-local exec --`. O `python3` direto falhava no clone, porque o do mise global não confia no `mise.toml` de uma pasta nova; por isso o README, este arquivo e o roteiro passaram a usar o `bin/mise-local`;
    - o download básico trouxe quatro arquivos com `sha256` novo, todos do Tatoeba (`eng_sentences`, `por_sentences`, `links` e `sentences_with_audio`). No inglês, são 2.536 frases novas, 7 removidas e 45 com o texto alterado; no português, 651, 3 e 4;
    - com o Tatoeba novo, a lição, as regras e as fichas saíram idênticas às commitadas, e o conjunto de referência ficou igual;
    - a varredura completa passou de 2.039.572 para 2.042.101 frases, com 3 disparos a mais: dois erros de verdade na `LN-A-AN` (*a orbiting*, *an moron*) e um disparo numa frase certa na `LN-3S-MISSING` (*What does he/she like to do?*), em que a barra esconde o *does*;
    - o manifesto e o `EVAL.md` novos **não** foram commitados: a máquina nova baixa uma exportação ainda mais recente, e o commit é feito uma vez, lá.
  - **O que foi corrigido no pipeline em 2026-12-01,** pelo agente de Python, com as regras no [`data/README.md`](../data/README.md) (`manifest.lock.json`):
    - o manifesto só muda quando o que foi baixado muda, e a mudança sai como `AVISO` no log. Antes, todo download regravava o `fetched_at`, e a árvore ficava suja mesmo sem nada novo;
    - o `catalog fetch` baixa de novo o episódio que está no manifesto mas não está no disco. Antes, num clone limpo, ele respondia "0 para baixar" em todas as fontes;
    - conferido sem baixar os podcasts: o teste `test_pipeline_lock.py`, o `catalog fetch --dry-run` no clone limpo, que lista 975 episódios (os 961 do manifesto e os 14 da BBC que falham), e duas fontes pequenas baixadas de novo sem mudar o manifesto. O `catalog fetch` de verdade e o `AVISO` num download real ficam para a máquina nova.
  - **O que fazer na máquina nova, em par:**
    1. depois do passo 3 do README, ver os `AVISO` do log e o `git diff data/pipeline/manifest.lock.json`. O esperado é só o Tatoeba, e talvez uma fonte `git` com commit novo;
    2. seguir a decisão do `data/README.md`: baixar de novo o que mudou, rodar o passo 4 e a varredura completa (`bin/mise-local exec -- python3 -B -m fluency.content.eval_linters --scan 3000000 --report data/content/linters/EVAL.md`), olhar os disparos novos e fazer o commit do manifesto e do `EVAL.md`;
    3. baixar os podcasts com `bin/mise-local exec -- python3 -m fluency.pipeline.catalog fetch` (uns 28 GB) e ver os `AVISO`. Um mp3 pode vir diferente se a fonte insere propaganda na hora do download (dedução do agente de Python, sem medição); se forem muitos, decidir em par antes do commit;
    4. decidir sobre a frase "0 disparo indevido no Tatoeba", no "Estado" abaixo. O `EVAL.md` chama cada disparo de candidato a falso positivo e traz frases certas entre os exemplos da `LN-3S-MISSING`, e o critério do "0" não foi achado nos docs (ponto levantado pelo Claude, 2026-12-01).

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
4. **Construção do app**, com os agentes especializados. A ~~**primeira entrega**~~ (item 61) foi **feita** em 2026-11-03, na `main` como `v0.8.0`: o drill de ponta a ponta, sem voz, em 9 fatias.
   - **As fatias:** pacote de conteúdo, app e Docker, tema, `Judge`, carga no banco, tentativas e nota do dia, lógica do drill, tela e integração.
   - **A fatia 9** foi uma revisão da branch inteira pelos três agentes, com as correções aprovadas pelo usuário.
   - **Conferido pelo usuário:** o teste da tela no navegador em 2026-11-02, e o Docker, com o Judge no mesmo pacote e sem o aviso do `libsctp.so.1`, em 2026-11-03.

   **A segunda entrega é a voz no drill** (item 62), na branch `feat/voz-no-drill`, para entrar como `v0.10.0`. O desenho foi aprovado em 2026-11-03 e está no item 62. A `v0.9.0` já está na `main`, com o README em Overview e Setup.
   - **As fatias:**
     1. ~~o contrato do serviço de transcrição, o serviço falso e o `Speech` real, mais as marcas `too_long` e `not_speech`~~: **feita** em 2026-11-03;
     2. ~~(2a) o botão de gravar, o envio e as gravações em FLAC, no S3 local~~: **feita** em 2026-11-06, com o teste no Chrome pendente (abaixo); ~~(2b) a tela do roteiro em `/benchmark`~~: **feita** em 2026-11-08, com o teste no Chrome pendente (abaixo);
     3. o serviço de transcrição com os modelos candidatos, no Docker, e o HTTPS;
     4. a gravação das 119 frases, no celular, e a escolha dos modelos em par;
     5. a integração e o tempo de resposta.

     As fatias 1 e 2 são feitas aqui, e as 3 a 5 no Dell, com o Claude Code de lá. **A próxima é a fatia 3.**
   - **A fatia 2a** (2026-11-06) foi conferida pelo Claude e revisada pelo agente de banco, e as decisões estão no item 62 e no [08](08-construcao-do-app.md#a-voz-na-tentativa) ("A voz na tentativa" e "A gravação no drill").
     - **O que ela tem:**
       - a migração `20261103200000_speech_models_and_recordings`, com a tabela `speech_models`, as palavras das duas transcrições e os dados da gravação na tentativa;
       - o gravador no navegador (`assets/js/recorder.js` e `flac.js`), com a libflac.js 5.6.0 em `assets/vendor/libflacjs/`, a barra de progresso e o id que não muda numa reconexão;
       - a conferência completa do FLAC no `Audio`;
       - o `Storage` (o S3 pelo próprio Req) e o `Recordings` (a chave, o envio na transação da tentativa, a criação do bucket e a limpeza da sobra na subida);
       - o VersityGW 1.10.0 no `mise.toml` e no `docker-compose.yml`, com os volumes `./storage/db` e `./storage/s3`, e o `.env` em três partes, com valores padrão, carregado pelo `mise.toml`.
     - **Os testes:** 929 no `mix test` (98 excluídos) e 1.028 com `:integration`, também sem as `S3_*` no ambiente; 740 no Python, também com a voz e os limites do Judge no ambiente. Compilação sem avisos em dev, test e prod.
     - **Pendente, com o usuário,** no [roteiro de testes](11-roteiro-de-testes.md):
       - **o teste no Chrome do PC,** em 127.0.0.1 (blocos C e D). Em 2026-11-08 foram feitos o pedido do microfone, gravar e ouvir, e daí veio o aviso de gravação muda ([08](08-construcao-do-app.md#a-gravação-no-drill)). No PC, o microfone do Astro MixAmp engasga também em outros serviços; o do *Modern USB-C Speaker* grava bem. O agente de Elixir viu no código que a transcrição de uma fala longa aparece inteira, sem limite, e que no `too_long` o aviso vem depois dela (2026-11-08).

         O serviço roteirizado recusa o áudio do navegador por falta do roteiro, então o FLAC gravado de verdade só passa pela transcrição no Dell, na fatia 3. O que o teste achar vira outro commit na branch;
       - **o Docker com o compose novo** (bloco G).
   - **A fatia 2b** (2026-11-08) foi desenhada pelos três agentes, feita pelo de Elixir e conferida pelo Claude, e as decisões estão no item 62 e no [08](08-construcao-do-app.md#o-roteiro-do-benchmark).
     - **O que ela tem:**
       - o `FluencyLab.Benchmark` (as frases, as já gravadas e guardar) e a tela `FluencyLabWeb.BenchmarkLive`, em `/benchmark`;
       - o upload e o gravador agora servem às duas telas: `FluencyLabWeb.AudioUpload` e `DrillComponents.audio_recorder/1`;
       - a cópia `elixir/priv/benchmark.jsonl`, gerada pelo `render.py`, que também passou a pedir a gravação pela tela no `RECORDING.md`.
     - **Os testes:** 951 no `mix test` (100 excluídos) e 1.051 com `:integration`; 740 no Python. Compilação sem avisos em dev, test e prod.
     - **Pendente, com o usuário:** o resto do teste do `/benchmark` no Chrome do PC, junto do teste da 2a ([roteiro de testes](11-roteiro-de-testes.md), bloco E).
   - **Na fatia 4, a decidir lá** (propostas dos agentes na 2b, 2026-11-08):
     - como o Python lê as gravações do S3: sem o `boto3`, que tem o mesmo problema do ReqS3 (item 62), com um GET assinado só com a biblioteca padrão (umas 30 linhas, estimativa do agente de Python), ou pelos arquivos da pasta do VersityGW, que fogem do padrão só de envio de arquivos ([05](05-arquitetura.md#dados-e-backup));
     - o script transcreve só a gravação cuja chave tem o hash do texto atual, confere o MD5 das amostras ao decodificar e lista para gravar de novo o que faltar ou falhar;
     - o JSONL do `score_stt.py` ganha os hashes do modelo (`config_sha256` e `speech_code_sha256`, como na `speech_models`), o `samples_sha256` e o `text_sha256`, e o agrupamento passa a ser pelo modelo e pelos dois hashes, para duas configurações do mesmo modelo não se misturarem.
   - **Antes da fatia 3:**
     - o usuário clona o projeto no Dell, do remoto privado, criado em 2026-12-01, e o configura, seguindo o "Setup" do README;
     - o usuário confere no Pi-hole os nomes do DNS local do Dell e dos aparelhos, para o HTTPS.
   - **No backup:**
     - o doc 05 pede os dados em JSON ou CSV, mas o `.tar.zst` leva o arquivo SQLite. Decidir quando o backup vier;
     - as gravações em FLAC somam uns 5 a 6 GB por ano, por estimativa dos agentes, e o zstd quase não as comprime;
     - o banco e o bucket são copiados e restaurados juntos (item 62), e as gravações do benchmark vão no mesmo bucket, em `benchmark/`. O usuário lembra que o S3 local exporta o bucket, e no VersityGW os objetos já são arquivos comuns, que uma cópia da pasta também leva (usuário, 2026-11-06).
   - **Ao retomar:**
     - cada fatia passa por um agente especializado, é conferida pelo Claude e apresentada ao usuário, e só tem commit depois da aprovação dele;
     - no PC de desenvolvimento, o Docker não está disponível para o Claude, então só o usuário roda o `docker compose up --build`, fora do ai-jail. O Docker dele é rootless, e o `.env` dele já tem `APP_USER=0`;
     - depois de mudar o código do julgamento: commit, `make_pack` (por `bin/mise-local exec --`), `docker compose up --build` e a carga do pacote. O pacote atual é o `2026.10.31-2`.
   - **Para testar o fluxo no navegador:** só com `mix phx.server`, porque a release do Docker não tem `Speech` e mostra um aviso. Os passos estão em `elixir/README.md`, "Para testar na máquina".
   - **Telas futuras do drill:** pedir o item por `next_session/1`, e não por `start/2`. Um `start` direto num item que já contou numa carga anterior do mesmo dia abre na pista, e a nova tentativa entraria na média.
   - **Com o detector de autocorreção:** de onde vem o lembrete breve (*work → works*), que hoje não tem dado.
   - **Com o usuário:** revisar as demais mensagens fixas em português, traduzidas pela agente (`elixir/priv/gettext/pt/LC_MESSAGES/default.po`). As 5 que o botão PT mostra na dica, as 3 da sessão desatualizada e as 2 das marcas `too_long` e `not_speech` foram aprovadas em 2026-11-03; as 8 da `/benchmark` e a da gravação muda, em 2026-11-08. O `mix gettext.extract --merge` cria um `pt/errors.po` que não usamos e precisa ser apagado.
   - **Pendências da revisão da fatia 9** (usuário, 2026-11-03):
     - **Na próxima mudança do julgamento,** porque mexem em arquivos que entram no `judge_code_sha256` e pedem pacote novo:
       - tirar o código morto: `SLOTS` e `CLOSED_SLOTS` de `frames.py`, e `normalize` de `lint.py`;
       - juntar os três leitores de JSONL;
       - trocar o `splitlines()` por `split("\n")`, como no Elixir. Hoje, um U+2028 dentro de uma nota pararia o Judge e não a carga.
     - **Quando importar:** as consultas repetidas por item no drill, que levam cerca de 6 ms com um ano de histórico (estimativa do agente).
     - **Com a tela de Configurações:** uma sessão aberta que atravessa uma mudança do `Settings` grava a versão nova, embora o limite de pedidos tenha vindo da antiga.
     - **A lista de campos aceitos** existe no Python (`make_pack`) e no Elixir (a carga), e nenhum teste confere se as duas batem.
   - **Tarefa separada:** trocar o `httpx` pelo `httpx2` nos testes do Python, por causa do aviso de obsoleto do Starlette.

   Pendências técnicas levantadas na reorganização:
   - ~~conferir o sha256 ao baixar de novo~~: **feito** em 2026-12-01 ([`data/README.md`](../data/README.md), `manifest.lock.json`);
   - no manifesto, a transcrição do episódio não tem checksum, e a entrada do episódio não tem `fetched_at`;
   - a revisão diária fica, por enquanto, como no doc 04: um comando rodado à mão. Rever o melhor caminho ao implementar (usuário, 2026-10-30);
   - ao finalizar o app, o usuário revê se o mise continua por `bin/mise-local`, com tudo em `tmp/mise`, ou passa a rodar normalmente (usuário, 2026-10-31).
5. **O que falta para estudar com o MVP, além da voz** (Fase 1 do [README](../README.md#roadmap); item 49):
   - o áudio do conteúdo: o Kokoro, com o Gemini de reserva. Quando o áudio das fichas for gerado, o usuário ouve os 210 da voz americana antes de eles entrarem;
   - a repetição espaçada (SM-2) e a tela Hoje;
   - o backup e a restauração;
   - a revisão diária.

   O Dell está pronto para ser configurado (usuário, 2026-11-03). A transcrição roda no processador, então a voz não precisa do driver nem do CUDA, que só entram com o LLM, na Fase 4.
6. **Depois:**
   - avaliar skills do Claude Code para Elixir e Python, no momento certo. Nenhuma das encontradas é oficial; ler o conteúdo antes de adotar, evitar *hooks* de terceiros e preferir uma skill nossa em `.claude/skills/` (usuário, 2026-10-30);
   - fala conectada (item 60), conteúdo avançado, na branch `content/fala-conectada`, depois do início da construção do app;
   - no dicionário: expressões comuns e *phrasal verbs*, com texto, áudio e exemplos, e uma forma de trazer conteúdo de redes sociais, com cuidado com a licença e a qualidade, porque ele não vem revisado (item 55);
   - lembretes extras, adiados pelo usuário em 2026-10-27;
   - um aviso ao abrir a tela do drill quando o S3 não responde, como o do `Judge`, com uma mensagem nova (usuário, 2026-11-06);
   - **na Fase 3:** desenhar a fala longa, como uma resposta de entrevista, nos módulos de monólogo e de conversa. O drill vai até 60 s, e o limite de duração do serviço de transcrição já é configurável (usuário, 2026-11-03);
   - ao integrar o LLM (Fase 4): uma tarefa para os ajustes e a calibração (prompt, configuração, personas, nível) e para decidir se entram ferramentas (item 12);
   - dicas de ouro na conversa (item 48, Fase 4);
   - pesquisar mais áudio real pronto, para os drills da Fase 2 (usuário, 2026-10-27). O usuário propõe trechos curtos de vídeos do YouTube, só o áudio, para fins educacionais (2026-11-03). A decidir na Fase 2: os termos do YouTube proíbem baixar sem um botão de download, mesmo um trecho curto, e a lei brasileira permite citar trechos para estudo, com a fonte (ponto levantado pelo Claude). Cada trecho guarda a fonte e a licença, como todo item;
   - definir o critério do estágio 2 do domínio, com semanas de dados reais e flags revisadas;
   - distribuir as até 3h diárias entre os blocos do doc 02, com os dados de uso (item 3);
   - na implementação: a forma exata de medir o tempo praticado por atividade (item 3);
   - mínimo de material por tema (item 30);
   - nível CEFR nos itens do conjunto de referência (item 25).

## Comandos úteis

Sempre da raiz do repositório:

```bash
export PYTHONPATH=python
bin/mise-local exec -- python3 -m fluency.pipeline.catalog status          # o que está marcado e o que já foi baixado
bin/mise-local exec -- python3 -m fluency.pipeline.catalog fetch           # baixa o que está marcado (retoma); não rode dois ao mesmo tempo
bin/mise-local exec -- python3 -m fluency.pipeline.catalog select --only <fonte> --latest N
bin/mise-local exec -- python3 -B -m fluency.content.build_week01          # monta a lição 1
bin/mise-local exec -- python3 -B -m fluency.content.eval_frames --battery data/content/packs/week-01/frame-battery-blind-2.jsonl   # moldes (--all lista as não reconhecidas)
bin/mise-local exec -- python3 -B -m fluency.content.validate_contractions # valida as fichas de contrações e gera o REVIEW.md
bin/mise-local exec -- python3 -B -m fluency.content.eval_linters --scan 3000000 --report data/content/linters/EVAL.md   # regras fixas (uns 4 min)
bin/mise-local exec -- python3 -m fluency.reminders.make_ics               # gera o .ics dos lembretes
bin/mise-local exec -- python3 -B -m fluency.judge.snapshot --check        # compara o julgamento com o retrato (--write grava de novo)
bin/mise-local exec -- sh -c 'PYTHONPATH=python python3 -B -m fluency.content.make_pack'   # gera o pacote em tmp/packs/; pede árvore limpa
bin/mise-local exec -- sh -c 'cd python && uv run --extra judge --extra speech pytest'   # testes do Python
bin/mise-local exec -- sh -c 'cd python && SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 5002'   # transcrição com o motor roteirizado
bin/mise-local exec -- sh -c 'cd python && uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 5001'   # Judge na máquina; lê tmp/packs/current ou JUDGE_PACK, e os limites em JUDGE_*_MAX_CHARS
bin/mise-local exec -- sh -c 'cd elixir && mix test'        # testes do Elixir (--include integration, com o Judge na 5001, a transcrição na 5002 e o VersityGW de testes na 5004)
bin/mise-local exec -- sh -c 'cd elixir && mix setup && mix content.load'   # o banco da máquina e o pacote nele, na primeira vez e a cada pacote
bin/mise-local exec -- overmind start                # o Procfile fora do Docker: Judge 5001, transcrição 5002, VersityGW 5003 e app 5000 (-l escolhe quais)
bin/mise-local exec -- sh -c 'cd elixir && mix content.load'   # carrega o pacote no banco (CONTENT_PACK ou tmp/packs/current); DATABASE_PATH troca o banco
docker compose up --build                           # app e Judge no Docker; pede o .env (veja o .env.example) e, para o Judge, o pacote
docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"   # carrega o pacote no banco, no Docker
curl -X POST http://127.0.0.1:5001/v1/reload        # o Judge lê o pacote current de novo, sem reiniciar
```
