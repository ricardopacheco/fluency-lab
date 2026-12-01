# 11 — Roteiro de testes

**Atualizado em:** 2026-12-01. Escrito em 2026-11-12, sobre a branch `feat/voz-no-drill`, no commit `55fbe39`.

O teste à mão do que já existe (seção 1) e o que dá para fazer sem o Dell (seção 2). O estado do projeto fica no [10](10-andamento.md).

**Status:** ⬜ pendente · ✅ ok · ❌ falhou · ⛔ bloqueado · ➖ não se aplica

**Como usar:** você testa e me conta o resultado; eu marco o status e a observação. O que falhar vira proposta de correção, com commit só depois do seu OK.

**De onde vem o "esperado":** dos docs 03 e 08, do README e do `elixir/README.md`. Onde está escrito *(dedução)*, é leitura minha do código ou dos docs, e não um comportamento registrado.

---

## Seção 1: testar o que já existe

**Primeiro, na máquina nova:** a tarefa prioritária do [10](10-andamento.md#retomada-numa-máquina-nova), sobre o manifesto depois do download refeito. Ela vem antes do A3, porque o `make_pack` recusa a árvore suja se o download trouxer conteúdo novo.

### A. Preparação da máquina (README, "Desenvolvimento")

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| A1 | `bin/mise-local install` | Termina sem erro, com tudo em `tmp/mise` | ⬜ | |
| A2 | `cp .env.example .env`, descomentar o `APP_USER=0`, `mkdir -p storage/db storage/s3` | O `.env` existe, com a voz ligada (`SPEECH_URL` e `S3_URL` sem comentário) | ⬜ | |
| A3 | `bin/mise-local exec -- sh -c 'PYTHONPATH=python python3 -B -m fluency.content.make_pack'` | Gera o pacote em `tmp/packs/`. Recusa se a árvore do git não estiver limpa | ⬜ | |
| A4 | `bin/mise-local exec -- sh -c 'cd elixir && mix setup && mix content.load'` | Cria `storage/fluency_lab_dev_voice.db` e carrega o pacote, sem aviso de versão | ⬜ | |
| A5 | `bin/mise-local exec -- overmind start` (com o Docker de pé: `-l speech,s3,app`) | Sobem o Judge (5001), a transcrição de teste (5002), o VersityGW (5003) e o app (5000) | ⬜ | |
| A6 | `curl http://127.0.0.1:5001/v1/health` e `curl http://127.0.0.1:5000/health` | Os dois respondem; o Judge mostra a versão do pacote | ⬜ | |

### B. Comandos de conteúdo e testes automáticos (README, passos 2, 4 e 6)

Antes: `export PYTHONPATH=python`. Os passos B4 a B7 precisam dos downloads básicos, em `tmp/downloads/` (README, "Desenvolvimento", passo 3).

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| B1 | `bin/mise-local exec -- python3 -B -m fluency.golden_set.validate` | Sem erro | ⬜ | |
| B2 | `bin/mise-local exec -- python3 -B -m fluency.judge.frames` | Sem erro | ⬜ | |
| B3 | `bin/mise-local exec -- python3 -B -m fluency.content.eval_frames --battery data/content/packs/week-01/frame-battery-blind-2.jsonl` | Certas: 202 aceitas e 198 não reconhecidas. Erradas: 26 por regra fixa, 163 não reconhecidas e 11 aceitas (doc 10) | ⬜ | |
| B4 | `bin/mise-local exec -- python3 -B -m fluency.content.build_week01` | Lição `reviewed`, e o `git status` continua limpo | ⬜ | |
| B5 | `bin/mise-local exec -- python3 -B -m fluency.content.validate_rules` | Sem erro, `git status` limpo | ⬜ | |
| B6 | `bin/mise-local exec -- python3 -B -m fluency.content.validate_contractions` | Sem erro, `git status` limpo | ⬜ | |
| B7 | `bin/mise-local exec -- python3 -B -m fluency.content.eval_linters` (com `--scan 3000000`, uns 4 min) | 0 falso positivo no conjunto de referência, `git status` limpo | ⬜ | |
| B8 | `bin/mise-local exec -- python3 -B -m fluency.judge.snapshot --check` | O julgamento bate com o retrato | ⬜ | |
| B9 | `bin/mise-local exec -- sh -c 'cd python && uv run --extra judge --extra speech pytest'` | 741 passam (doc 10) | ✅ 2026-12-01 | Rodado pelo Claude, antes da formatação |
| B10 | `bin/mise-local exec -- sh -c 'cd elixir && mix test'` | 951 passam, 100 excluídos (doc 10) | ✅ 2026-12-01 | Rodado pelo Claude, antes da formatação |
| B11 | Com A5 de pé e o VersityGW de testes na 5004 (README, passo 6): `mix test --include integration` | 1.051 passam (doc 10) | ⬜ | |
| B12 | `bin/mise-local exec -- python3 -m fluency.reminders.make_ics` | Gera `data/reminders/fluency-lab.ics` igual ao commitado | ⬜ | |

### C. Drill com a resposta digitada (`/drill`)

Antes: comentar `SPEECH_URL` e `S3_URL` no `.env`, rodar `mix setup && mix content.load` de novo (o banco passa a ser `storage/fluency_lab_dev.db`) e subir com `overmind start -l judge,app`. Você testou esta tela em 2026-11-02; ela mudou depois, na revisão da fatia 9 e na voz.

O item que aparece é o da fila do dia, então os testes dizem "num item do tipo X". Exemplos de itens: `W01-001` (PT → EN, "Eu preciso dormir."), `W01-026` (transformação, "I work at home. (she)"), `W01-051` (pergunta pessoal, "What do you do?"), `W01-076` (frase-ponte).

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| C1 | Abrir `http://127.0.0.1:5000/drill` | A pista do item, o progresso sobre o total de itens ativos (100, na lição 1), o campo de texto e o aviso de que digitar só existe em desenvolvimento | ⬜ | |
| C2 | Responder certo (em `W01-026`: `She works at home.`) | Selo *Correct*, a sua resposta e os outros bons exemplos, com o registro (neutro, formal, informal) e as notas. *Next* leva ao próximo item | ⬜ | |
| C3 | Responder errado com erro de regra (em `W01-026`: `She work at home.`) | Só a dica (*he/she/it → verb + s*), com o trecho errado marcado na sua fala. Nenhum bom exemplo e nenhuma resposta | ⬜ | |
| C4 | Na dica, tocar no botão PT | A regra em português e as mensagens do cartão traduzidas. Fechar e abrir de novo não muda nada na tela | ⬜ | |
| C5 | Na dica, errar de novo | A resposta certa destacada (neutra), os outros bons exemplos, a regra curta e o riscado da sua fala, palavra por palavra | ⬜ | |
| C6 | Tocar em *Say it out loud* e digitar a resposta certa | Tela de treino ("This is practice and doesn't count"), e depois o próximo item | ⬜ | |
| C7 | Enviar o campo vazio (não reconhecida) num item PT → EN | *Form not recognized* e o resumo da regra do item | ⬜ | |
| C8 | O mesmo numa frase-ponte | *Form not recognized* e as 2 primeiras palavras (*Try starting with: Let me…*) | ⬜ | |
| C9 | O mesmo numa pergunta pessoal | A estrutura do item (*Try this structure:*) | ⬜ | |
| C10 | Depois de C7, enviar vazio de novo | Os bons exemplos, sem resposta destacada, e depois o treino | ⬜ | |
| C11 | Digitar `a\|b` (as duas transcrições divergem) | *Sorry, could you say that again?*, com *Request 1 of N. This try doesn't count.* | ⬜ | |
| C12 | Errar (dica) e, na segunda tentativa, enviar vazio ou `a\|b` | Aviso breve de que o app não entendeu e de que o item volta amanhã, e o drill segue para o próximo | ⬜ | |
| C13 | Parar na dica e recarregar a página | O item reabre na dica, com a sua fala, e a segunda tentativa vale normalmente | ⬜ | |
| C14 | Num feedback com contração, tocar no link da ficha | A ficha abre, com *How it sounds* e as formas US e UK | ⬜ | |
| C15 | Colar mais de 1.000 caracteres | Cartão de não reconhecida com *Too long to check. Answer in one or two sentences.* O aviso vem depois da transcrição inteira | ⬜ | |
| C16 | Digitar uma "palavra" de mais de 64 caracteres | *We couldn't check that answer. Please try again.* | ⬜ | |
| C17 | C15 e C16 na largura do celular (DevTools) | O campo e o botão continuam na tela, e a palavra longa não estoura a largura. Se estourar, a correção é de CSS e vem como proposta | ⬜ | |
| C18 | Abrir o mesmo item em duas abas, responder numa e depois na outra | Na segunda: aviso de que o item foi respondido em outra tela, e o drill segue, sem gravar | ⬜ | |
| C19 | `overmind stop judge`, recarregar e tentar enviar | Aviso de que o Judge não responde. No envio, o erro diz que nada foi guardado, e o campo mantém o texto. `overmind restart judge` volta ao normal | ⬜ | |
| C20 | Olhar o log do app (`overmind connect app`) depois de algumas respostas | A resposta não aparece no log: o campo `answer` sai filtrado | ⬜ | |
| C21 | Terminar a fila do dia (opcional: são os 100 itens) | *That's all for today.* | ⬜ | |

### D. Drill com a voz (`/drill`)

Antes: `SPEECH_URL` e `S3_URL` sem comentário no `.env` e `overmind start` completo (A5). A transcrição de teste recusa o áudio do navegador, então aqui o resultado nunca chega a ser julgado: o que se testa é o gravador e o envio.

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| D1 | Abrir `/drill` no Chrome, em `127.0.0.1` | O botão de gravar no lugar do campo, e o pedido do microfone ao tocar | ✅ 2026-11-08 | |
| D2 | Gravar, parar e tocar em *Listen* | Mostra o tempo gravado e toca a gravação | ✅ 2026-11-08 | Astro MixAmp engasga; o Modern USB-C Speaker grava bem |
| D3 | Gravar com o microfone no mudo do sistema | *No sound was captured. Check that the microphone isn't muted.* Nada é enviado | ⬜ | Aviso criado depois do teste de 2026-11-08 |
| D4 | Gravar e tocar em *Try again* | A gravação é descartada e o botão de gravar volta | ⬜ | |
| D5 | Gravar e tocar em *Send* | A barra de progresso mostra o envio e depois corre sem número. No fim, um aviso de que a resposta não pôde ser transcrita e de que nada foi guardado *(dedução: é a recusa da transcrição de teste)*. A gravação continua ali para enviar de novo | ⬜ | |
| D6 | Gravar por mais de 50 s | A contagem regressiva dos últimos 10 s aparece dentro do botão de parar | ⬜ | |
| D7 | Deixar chegar a 60 s | A gravação para sozinha, com *The recording stopped at the 1-minute limit.* | ⬜ | |
| D8 | Gravar, não enviar, e derrubar a conexão (`overmind restart app`) | Depois da reconexão, a gravação ainda está lá | ⬜ | |
| D9 | Bloquear o microfone nas permissões do site e tocar em gravar | *Microphone access is blocked. Allow it in the browser's site settings and try again.* | ⬜ | |
| D10 | `overmind stop s3` e recarregar | *(dedução)* O drill ainda abre; o aviso de S3 fora do ar ao abrir o drill é uma pendência registrada (doc 10, "Depois"). No envio, erro sem guardar nada | ⬜ | |

### E. Roteiro do benchmark (`/benchmark`)

Só o VersityGW e o app precisam estar de pé (`overmind start -l s3,app`).

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| E1 | Abrir `http://127.0.0.1:5000/benchmark` | A primeira frase ainda não gravada, o progresso e o aviso de ler exatamente como está, inclusive os erros | ⬜ | |
| E2 | Gravar e ouvir | Como no drill | ✅ 2026-11-08 | |
| E3 | Tocar em *Send* | *Saving the recording…* e depois a próxima frase não gravada | ⬜ | |
| E4 | Voltar com *Previous* à frase enviada | A marca *Recorded* | ⬜ | |
| E5 | Achar o FLAC em `storage/s3/fluency-lab-dev-voice/benchmark/<ID>/` e tocar no player da máquina | O arquivo toca, e é a sua gravação | ⬜ | |
| E6 | *Previous* e *Next* | Seguem a ordem do roteiro, e a URL muda (`?id=GS-...`) | ⬜ | |
| E7 | Gravar sem enviar e recarregar a página | Volta à mesma frase, com a gravação ainda no aparelho | ⬜ | |
| E8 | Regravar uma frase já enviada | Sobrescreve: continua um arquivo só na pasta da frase | ⬜ | |
| E9 | Abrir `/benchmark?id=NAO-EXISTE` | Abre na primeira não gravada | ⬜ | |
| E10 | Gravar no mudo e enviar | O aviso de gravação muda, e nada é guardado | ⬜ | |
| E11 | `overmind stop s3` e recarregar | Um aviso no lugar do gravador, pedindo para recarregar a página | ⬜ | |

### F. Aparência e outras páginas

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| F1 | `/drill` e `/benchmark` nas três larguras (celular, tablet, desktop) | Como nos esboços aprovados (`prototyping/esbocos/`). No tablet e no desktop, o drill tem a barra lateral: só o tema antes da resposta; depois, a ficha, as frases do tema já praticadas e, no passo 3, o cartão de feedback | ⬜ | |
| F2 | Trocar entre tema claro e escuro | As duas telas legíveis nos dois temas, com as cores do Design System | ⬜ | |
| F3 | Abrir `/dev/theme` | Todos os tokens aplicados, nos dois temas | ⬜ | |
| F4 | Abrir `/` | *(dedução)* Ainda é a página padrão do Phoenix; a tela Hoje não foi construída | ⬜ | |
| F5 | Abrir `/dev/dashboard` | O LiveDashboard do Phoenix | ⬜ | |

### G. Docker com o compose novo

Você roda, fora do ai-jail. Pare o overmind antes, porque o app e o Judge do Docker usam a 5000 e a 5001.

| # | Como fazer | Esperado | Status | Obs |
|---|---|---|---|---|
| G1 | `docker compose down`, `mkdir -p storage/db storage/s3` e `mv storage/fluency_lab.db* storage/db/` | O banco antigo, com o `-wal` e o `-shm`, fica em `storage/db/` | ⬜ | Só vale com um banco do compose antigo. Numa máquina formatada não há, e o passo vira ➖ *(dedução)* |
| G2 | `docker compose config` | Resolve sem erro. O `user` do serviço `s3` tem um valor padrão dentro de outro: conferir se sai `0` com o `APP_USER=0` | ⬜ | |
| G3 | `docker compose up --build -d` | Constrói e sobe, sem o aviso do `libsctp.so.1` | ⬜ | |
| G4 | `docker compose exec app bin/fluency_lab eval "FluencyLab.Release.load_content()"` | Carrega o pacote, sem aviso de que o Judge está noutro pacote | ⬜ | |
| G5 | `docker compose ps` | O `app` e o `s3` como *healthy*; o `s3` sem porta fora do Compose | ⬜ | |
| G6 | `curl http://127.0.0.1:5001/v1/health` e `curl http://127.0.0.1:5000/health` | Os dois respondem | ⬜ | |
| G7 | Abrir `http://127.0.0.1:5000/drill` | O aviso de que a fala não está configurada nesta instalação, sem campo e sem gravador | ⬜ | |
| G8 | Abrir `http://127.0.0.1:5000/benchmark` | O aviso de que as gravações não podem ser guardadas nesta instalação | ⬜ | |
| G9 | Abrir `http://127.0.0.1:5000/dev/theme` | Não existe (404) | ⬜ | |
| G10 | `curl -X POST http://127.0.0.1:5001/v1/reload` | O Judge lê o pacote de novo, sem reiniciar | ⬜ | |

---

## Seção 2: o que dá para fazer agora, sem o Dell

São propostas minhas, tiradas do doc 10. Nada começa sem o seu OK, e a ordem é você quem decide depois dos testes. O que os testes da seção 1 acharem entra aqui, no topo.

### Achados dos testes

(vazio por enquanto)

### Nesta branch, coisas pequenas

| # | O quê | Origem | Observação |
|---|---|---|---|
| P1 | Aviso ao abrir o drill quando o S3 não responde, como o do Judge | doc 10, "Depois" (usuário, 2026-11-06) | Pede uma mensagem nova, em inglês e em português, para você aprovar |
| P2 | Revisar as mensagens fixas em português que ainda não foram aprovadas | doc 10, "Com o usuário" | É revisão sua; eu preparo a lista das que faltam |
| P3 | Teste que confere se a lista de campos aceitos bate entre o `make_pack` e a carga do Elixir | doc 10, revisão da fatia 9 | Só teste, não mexe no julgamento |
| P4 | Trocar o `httpx` pelo `httpx2` nos testes do Python | doc 10, "Tarefa separada" | Preciso conferir antes se o `httpx2` existe e serve; hoje é só um nome no doc |

### Outra branch, uma mudança do julgamento (pede pacote novo)

| # | O quê | Origem | Observação |
|---|---|---|---|
| P5 | Tirar o código morto (`SLOTS`, `CLOSED_SLOTS`, `normalize`), juntar os três leitores de JSONL e trocar o `splitlines()` por `split("\n")` | doc 10, revisão da fatia 9 | As três mexem no `judge_code_sha256`, então vão juntas, com retrato e pacote novos |

### Outra branch, o que falta para o MVP além da voz (doc 10, passo 5)

| # | O quê | Depende do Dell? | Observação |
|---|---|---|---|
| P6 | Repetição espaçada (SM-2) e a tela Hoje | Não | A maior das quatro. A tela Hoje já tem esboço aprovado, e o `/` deixa de ser a página do Phoenix |
| P7 | Backup e restauração | Não para escrever; a prova real é no Dell | Antes, decidir se o backup leva o SQLite ou JSON/CSV, como pede o doc 05 |
| P8 | Revisão diária | Não | Hoje é um comando rodado à mão (doc 04); o caminho ainda está por rever |
| P9 | Pipeline: o checksum da transcrição e o `fetched_at` do episódio no manifesto | Não | Pendências técnicas da reorganização. A comparação do sha256 ao baixar de novo foi feita em 2026-12-01 |

### Fica para o Dell

- O áudio do conteúdo (Kokoro): *(dedução)* a geração roda melhor lá, e a checagem de cada áudio usa os dois modelos de transcrição, que só existem depois da fatia 3.
- As fatias 3 a 5 da voz.

### Minha recomendação de ordem

1. Os achados dos testes.
2. P1 e P3, que são pequenas e fecham a branch da voz mais redonda.
3. P6, em outra branch, porque é o que mais falta para estudar com o MVP e não depende do Dell.
