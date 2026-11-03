# Fluency Lab: o app

O app Phoenix do Fluency Lab. Como rodar localmente e com Docker está no [README da raiz](../README.md), e as decisões de construção, em [`docs/08`](../docs/08-construcao-do-app.md).

O `AGENTS.md` veio do gerador do Phoenix (`mix phx.new`) e traz as convenções do framework.

## Judge

`FluencyLab.Judge` fala com o serviço de julgamento, pelo contrato [`data/contracts/judge/v1.json`](../data/contracts/judge/v1.json). O endereço vem de `JUDGE_URL`, e o padrão é `http://127.0.0.1:8001`. Nos testes, a implementação é o `FluencyLab.Judge.Mock` (Mox), e `FluencyLab.JudgeContract` traz o que cada exemplo do contrato deve devolver.

| Função | Sucesso | Erros |
|---|---|---|
| `judge(item_id, answer, pack)` | `{:ok, %Verdict{result, hits, review, pack_version, content_sha256}}` | `:no_pack`, `{:unavailable, motivo}`, `:unknown_item`, `:answer_too_long`, `:invalid_request`, `{:pack_mismatch, %{expected, got}}`, `:out_of_contract` |
| `health()` | `{:ok, %Status{}}` | `{:no_pack, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |
| `reload()` | `{:ok, %Status{}}` | `{:rejected, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |

- **`pack`** é o pacote que o app carregou, `%{version, content_sha256}`, de `Content.Load.pack/1`. Toda resposta de outro pacote, pela versão ou pelo `content_sha256`, vira `:pack_mismatch`, mesmo um 404, e nenhum veredito é entregue (regra 8 da carga, [docs/03](../docs/03-requisitos-do-app.md)). `expected` e `got` trazem os dois valores, e `Verdict.pack/1` e `Status.pack/1` dão o pacote de um veredito e do serviço.
- **`content_sha256`** vem em toda resposta, junto de `pack_version`, e os dois são `nil` juntos, sem pacote. Faltar um, ou vir só um, é `:out_of_contract`.
- **Valores:** `result` é `:certo`, `:errado` ou `:nao_reconhecido`; `review` é uma lista de `:conflito`, `:lacuna_aberta`, `:reticencias` e `:nao_reconhecido`. Valor desconhecido vira `:out_of_contract`, e nunca um átomo novo ou um veredito parcial.
- **Marcar um achado na tela:** use `hit.span`, e não `start` e `end`, que contam na resposta sem hesitações. O `span` também não é o texto exato da fala, então `FluencyLabWeb.DrillText.segments/3` o procura com tolerância (veja [a tela do drill](#a-tela-do-drill)).
- **Sem retentativa**, nem no `GET`. Para saber por que está sem pacote, chame `health()`.

**A resposta do usuário não vai para log, erro nem `inspect`.** O cliente não usa o `Logger`, os erros só carregam átomos e pacotes conferidos, o `hit.span` fica fora do `inspect` e o cliente não levanta exceção com a resposta. O `test/fluency_lab/judge/privacy_test.exs` confere com um serviço que devolve a resposta em todos os campos. Quem guarda a resposta, como num *assign* do LiveView, precisa cuidar do mesmo.

**Tempos** (proposta do Claude; medidos com o serviço na máquina de desenvolvimento, em 2026-10-31):

| Tempo | Valor | De onde vem |
|---|---|---|
| Julgar e saúde | 500 ms | O pior caso do serviço é de cerca de 26 ms ([`data/README.md`](../data/README.md)). Pelo cliente, a resposta de 999 caracteres levou até 10 ms, e o julgamento durante recargas seguidas, até 123 ms. A folga é uma estimativa, para o Dell e para a recarga. |
| Recarga | 5 s | Levou até 171 ms. A folga, de cerca de 30 vezes, é uma estimativa, porque o pacote vai crescer. |
| Conexão | 500 ms | Estimativa: o serviço fica na mesma máquina ou na rede de casa. |

Os testes de `:integration` usam `JUDGE_STATE` para saber em que estado o serviço está: `loaded` (o padrão), `no_pack` ou `current_altered`, como no contrato. A recarga de um pacote bom só roda se o `current` do disco (`CONTENT_PACK` ou `tmp/packs/current`) já for o pacote do serviço, pela versão e pelo `content_sha256`; senão, o teste é pulado com a razão, e o serviço continua com o que tem. `FluencyLab.JudgeIntegration`, em `test/support/`, traz isso e o `setup` dos testes de integração do drill.

## Content

`FluencyLab.Content` guarda o pacote de conteúdo no banco, pelas regras da carga ([docs/03](../docs/03-requisitos-do-app.md#conteúdo)). O motivo do esquema e as recusas estão em [docs/08](../docs/08-construcao-do-app.md#carga-do-pacote).

| Função | Devolve |
|---|---|
| `load_pack(path, opts)` | `{:ok, %{status: :loaded \| :unchanged, load: %Load{}}}`, ou o erro `{:refused, problemas}`, `{:older_pack, %{pack, loaded}}` ou `{:database, mensagem}`. Os dois argumentos são opcionais: sem `path`, usa `CONTENT_PACK`, e `allow_older: true` aceita um pacote mais antigo. |
| `current_load()` | A carga em uso: `version`, `content_sha256`, `git_commit`, `item_count`, `rule_count`, `card_count`, `linter_count`, `contractions_key_pt`, `contractions_key_en` e `changes`. `nil` antes da primeira. `Load.pack(load)` dá o pacote que `Judge.judge/3` recebe. |
| `fetch_current_load()` | `{:ok, %Load{}}` ou `{:error, :no_pack}` |
| `current_version()` | A versão em uso |
| `get_item(id)` | `%Item{type, retired_load_id, current_version: %ItemVersion{}}`, mesmo aposentado |
| `fetch_active_item(id)` | `{:ok, %Item{}}`, com a versão atual, ou `{:error, :unknown_item \| :retired_item}` |
| `get_item_version(id)` | A versão exata que uma tentativa praticou |
| `list_active_items()` | Os itens ativos, por ID, com a versão atual |
| `get_rule(id)`, `get_card(contraction)` | A regra e a ficha, mesmo aposentadas |
| `list_active_cards()` | As fichas ativas |
| `judge_status()` | `{:ok, pacote}` ou `{:error, {:different_pack, %{loaded, judge}} \| {:no_pack, problemas} \| {:unavailable, motivo} \| :out_of_contract}` (regra 8). Compara a versão e o `content_sha256`, e `loaded` é `nil` antes da primeira carga. Não chama o `reload`. |

- **`%ItemVersion{}`:** `number`, `theme`, `cefr`, `ai_generated`, `prompt`, `accepted`, `frames`, `model_answer`, `structure`, `examples`, `linters_off`, `rule_ids`, `registers`, `notes` e `source`, como no [formato do item](../data/README.md#itemsjsonl). A licença sai de `ItemVersion.license/1`.
- **`type`** é `:cue_pt`, `:transform`, `:frame` ou `:chunk`. Os JSONs têm chaves em string, e `changes` também: `load.changes["items"]["retired"]`.
- **A repetição espaçada** fica ligada a `item.id`.

**O comando:**

```bash
mix content.load [--path PASTA] [--allow-older]
bin/fluency_lab eval 'FluencyLab.Release.load_content()'     # ou load_content(path: "...", allow_older: true)
```

Os dois sobem só o banco, rodam as migrações que faltarem, carregam e comparam o pacote com o do `Judge`, pela versão e pelo `content_sha256`. Pacote recusado sai com o código 1; `Judge` noutro pacote ou fora do ar só gera um aviso, sem desfazer a carga, e o comando nunca chama o `reload`.

## Settings

`FluencyLab.Settings` guarda os valores configuráveis, com histórico. A primeira versão nasce na migração, então `current/0` sempre tem o que devolver, inclusive nos testes.

| Função | Devolve |
|---|---|
| `current()` | `%Version{id, values: %Values{}, inserted_at}`, a versão em vigor |
| `update(attrs)` | `{:ok, %Version{}}`, com uma versão nova, ou `{:error, changeset}`. Sem mudança real, a versão em vigor. |
| `get_version(id)`, `list_versions()` | Uma versão; todas, da mais nova para a mais antiga |

| Valor | Primeira versão | De onde vem | Faixa aceita (estimativa do agente) |
|---|---|---|---|
| `points_correct` | 100 | [docs/03](../docs/03-requisitos-do-app.md#repetição-espaçada-guiada-pela-pontuação); docs/07, itens 21 e 59 | 0 a 100 |
| `points_self_corrected` | 50 | Idem | 0 a 100, entre a errada e a certa |
| `points_wrong` | 0 | Idem | 0 a 100 |
| `repeat_requests` | 3 | [docs/03](../docs/03-requisitos-do-app.md#ouvinte-exigente); docs/07, item 49 | 0 a 10 |
| `chunk_hint_words` | 2 | [docs/03](../docs/03-requisitos-do-app.md#fluxo-de-correção), por estimativa do Claude | 1 a 10 |

## Attempts

`FluencyLab.Attempts` guarda o histórico de aprendizagem, sem conduzir o drill: quem chama passa o que já aconteceu. O esquema e o porquê estão em [docs/08](../docs/08-construcao-do-app.md#esquema-das-tentativas).

| Função | Devolve |
|---|---|
| `record_attempt(attrs, opts)` | `{:ok, %Attempt{}}` ou o erro `:fake_speech_refused`, `{:invalid, campos}`, `:no_pack`, `:unknown_item`, `:retired_item`, `{:pack_mismatch, %{expected, got}}`, com os pacotes, ou `{:database, mensagem}` |
| `record_support(attempt_id, kind, opts)` | `{:ok, %SupportEvent{}}` ou o erro `:unknown_attempt`, `:unknown_card`, `{:invalid, campos}` ou `{:database, mensagem}`. `kind` é `:hint_shown`, `:examples_seen`, `:pt_opened` ou `:card_opened`, este com `card: "I'm"`. Abrir duas vezes gera duas linhas, menos o PT, que conta uma vez por tentativa: da segunda vez, devolve o evento da primeira, sem gravar outro. |
| `record_discard(item_id, opts)` | `{:ok, %Discard{}}` ou o erro `:unknown_item` ou `{:database, mensagem}` |
| `today(opts)` | A data local de agora, a mesma que a gravação usaria |
| `day_score(item_id, date)` | A nota do item no dia, ou `nil` sem tentativa que conte, o que é diferente de 0 |
| `day_scores(date)` | `%{item_id => nota}`, só dos itens com nota |
| `day_average(date)` | A média das notas dos itens no dia, para a tela Hoje, ou `nil` |
| `counted_item_ids(date)` | Um `MapSet` com os itens que já contaram no dia, os que o drill pula |
| `not_counted_by_item(date)` | `%{item_id => %{motivo => quantas}}`, o que não contou no dia. `Drills.Session.closed_today?/1` diz, a partir disso, se o item foi encerrado |
| `pending_hint(item_id, date)` | O `%Attempt{}` em que o item parou na dica depois de um primeiro erro, para reabrir a sessão perdida, ou `nil`. Vale quando a última tentativa do item no dia, de qualquer tipo, é a única errada contada do dia, não há no dia nenhuma certa contada sem autocorreção, e ela foi julgada na carga em uso ([docs/08](../docs/08-construcao-do-app.md#organização-de-drills-e-speech)). |
| `pending_hint_item_ids(date)` | Um `MapSet` com os itens parados assim, que continuam na fila |
| `last_attempt_id(item_id, date)` | O `id` da última tentativa do item no dia, de qualquer tipo, ou `nil`. É o que o `Drills` confere para recusar uma sessão desatualizada. |
| `practiced_item_ids(ids)` | Dos itens `ids`, os que já contaram em algum dia, do praticado por último ao mais antigo |
| `support_summary(item_id, date)` | `hint_shown`, `examples_seen`, `card_opened`, `pt_opened`, `repeat_requests` e `discards` |

Todas as de gravação aceitam `now:`, um instante em UTC, para os testes. A nota é arredondada para baixo, e a média do dia usa as notas já arredondadas.

```elixir
Attempts.record_attempt(%{
  item_id: "W01-001",
  verdict: verdict_da_exibicao,        # %Judge.Verdict{}, de cada transcrição
  proof_verdict: verdict_da_prova,
  transcripts: %Transcripts{display: "...", proof: "..."},
  speech_origin: :fake,                # ou :local
  speech_model: "fake",                # a identificação que o Speech der
  # Opcionais:
  kind: :drill,                        # :training_repeat, :end_of_day
  after_error: false,                  # true na nova tentativa depois de um erro
  not_understood: false,               # true na gravação que diverge, esgotados os pedidos
  self_corrected: false                # true quando o detector vier
})
```

- **O que quem chama decide:** em que ponto do fluxo a tentativa está (`kind`, `after_error`, `not_understood`). O resultado, se conta, o motivo e os pontos saem de `Attempts.Outcome`, e o item, a versão, a carga, o `Settings` e a data, do banco e do relógio.
- **O mesmo pacote:** os dois vereditos precisam ser do pacote carregado agora, pela versão e pelo `content_sha256`. Se uma carga passou no meio, a gravação recusa com `:pack_mismatch`, e nada entra.
- **A barra lateral não conta:** o que se abre nela simplesmente não chama `record_support/3`.
- **`counted_item_ids/1` só traz o que contou.** O item encerrado no dia sem nenhuma tentativa contada fica de fora, e `Drills.queue/1` o pula com `not_counted_by_item/1`.
- **A fala do usuário:** o `Attempt` e o `Transcripts` escondem as transcrições e os `span` no `inspect`, e nada aqui os registra em log. Os testes estão em `test/fluency_lab/attempts/privacy_test.exs`. Quem guarda o `Attempt` ou os textos num *assign* precisa cuidar do mesmo.
- **Tentativa digitada:** só em desenvolvimento e nos testes, e um banco nunca mistura origens.

**O fuso:** `APP_TIMEZONE`, um nome da base IANA. Na máquina, o padrão é `America/Sao_Paulo`; na release, a variável é obrigatória, e um nome inválido impede a subida ([docs/08](../docs/08-construcao-do-app.md#o-fuso)).

## Speech

`FluencyLab.Speech` devolve as duas transcrições de um envio. A implementação vem da configuração: `Speech.Fake` em desenvolvimento e nos testes, e `Speech.NotConfigured` na release, enquanto não existe o `Speech` real. O falso fica em `lib_dev/`, fora do que a release compila.

| Função | Sucesso | Erros |
|---|---|---|
| `transcribe({:typed, texto})` | `{:ok, %Transcription{display, proof, model, origin}}` | `:not_configured`, `:invalid_input`, `{:unavailable, motivo}` |
| `input_mode()` | `:typed` no falso e `:none` na release: o que a tela pode oferecer | |

No falso, `a|b` dá a transcrição de exibição `a` e a de prova `b`, com os espaços em volta tirados. `display` e `proof` ficam fora do `inspect`, e nenhum erro traz a entrada.

## Drills

`FluencyLab.Drills` conduz o drill, e `FluencyLab.Drills.Session`, pura, decide o fluxo ([docs/08](../docs/08-construcao-do-app.md#organização-de-drills-e-speech)). Cada função que muda algo recebe a sessão e devolve a próxima; num erro, a sessão continua sendo a que quem chama já tem.

| Função | Devolve |
|---|---|
| `queue(opts)` | `%{items: [id], done: n, total: n}`: a fila do dia, para o progresso (*19 / 25*). O item parado na dica vem na frente e não entra em `done`. |
| `next_session(opts)` | `{:ok, %Session{}}`, `:finished` quando a fila acaba, ou `{:error, :no_pack}`. A fila e a abertura leem o banco numa transação, que no WAL do SQLite vê um instante só: uma carga no meio não faz o item escolhido virar `:unknown_item` ou `:retired_item`. |
| `start(item_id, opts)` | `{:ok, %Session{}}` ou o erro `:no_pack`, `:unknown_item` ou `:retired_item`. Se o item parou na dica hoje, a sessão reabre em `:hint`, sem gravar nada; senão, em `:prompt`. A sessão guarda o pacote (`pack`), o dia (`day`) e a última tentativa do item nele (`seen_attempt_id`). |
| `input_mode()` | `:typed` ou `:none`, de `Speech.input_mode/0` |
| `practiced_in_theme(session, limite)` | As respostas destacadas de outros itens do mesmo tema já praticados, para a barra lateral. O limite padrão é 3. |
| `view(session)` | `%Session.View{}`, o que a tela mostra agora |
| `submit(session, {:typed, texto}, opts)` | `{:ok, próxima}` ou o erro abaixo. `self_corrected: true` é o campo do detector, por enquanto. |
| `discard(session, opts)` | `{:ok, session}`, com o descarte contado, ou `{:error, {:invalid_event, estado} \| {:record, motivo}}` |
| `advance(session)` | `{:ok, próxima}` no botão *Next* ou *Say it out loud*, ou `{:error, {:invalid_event, estado}}` |
| `open_pt(session, opts)` | `{:ok, [rule_pt]}`, vazio numa dica sem regra, com `:pt_opened` registrado uma vez por tentativa. Fora da dica, `{:error, {:invalid_event, estado}}`; os outros erros são os de `Attempts.record_support/3`, como `:unknown_attempt` e `{:database, mensagem}`. |
| `open_card(session, contração, opts)` | `{:ok, %Card{}}`, com `:card_opened` registrado, ou o erro `:no_feedback`, sem tentativa na tela, ou um de `Attempts.record_support/3`: `:unknown_card`, `:unknown_attempt` ou `{:database, mensagem}`. Na barra lateral, a tela chama `Content.get_card/1`, que não registra. |

Todas aceitam `now:`, um instante em UTC, para os testes.

**Os erros de `submit/3`:**

| Erro | O que quer dizer | O que a tela faz |
|---|---|---|
| `{:judge, motivo}` | O `Judge` não julgou: `:no_pack`, `{:unavailable, _}`, `{:pack_mismatch, _}` e os demais. Nada foi gravado (regra 8). | Avisa e deixa repetir com a mesma sessão |
| `{:speech, motivo}` | Sem transcrição. Na release, `:not_configured`. Nada foi gravado. | Avisa |
| `{:pack_changed, %{session, loaded}}` | Uma carga passou desde o começo da sessão, antes de julgar ou entre o julgamento e a gravação, com as versões. Nada foi gravado. | Avisa brevemente e pede `next_session/1` |
| `{:stale_session, :day_changed \| :item_changed}` | A sessão está desatualizada: o dia de estudo virou desde que ela abriu, ou outra tentativa do item entrou no dia, de outra aba ou de outro aparelho. A conferência é feita na mesma transação da gravação, e nada foi gravado. | Avisa brevemente e pede `next_session/1` |
| `{:record, motivo}` | O `Attempts` recusou, e nada foi gravado | Avisa |
| `{:invalid_event, estado}` | A sessão não espera gravação | É erro de programação |

**Os estados:**

| Estado | Mostra (em `%View{}`) | O que vem depois |
|---|---|---|
| `:prompt` | `prompt` | `submit`, `discard` |
| `:say_again` | `prompt`, `repeat: %{request, limit}` | `submit`, `discard` |
| `:hint` | `you`, `marked`, `hint`, `opens_cards`. Nunca `answer` nem `examples`. | `submit`, `discard` |
| `:not_recognized` | `you`, `hint` | `submit`, `discard` |
| `:self_corrected` | `you` | `submit`, `discard` |
| `:correct` | `you`, `answer`, `examples` | `advance` para `:done` |
| `:answer` | `you`, `marked`, `opens_cards`, `answer`, `examples`, `rules`, com `%{id, title, reminder, rule_en, wrong}` | `advance` para `:training` |
| `:not_understood`, `:not_recognized_again` | `examples` | `advance` para `:training` |
| `:training` | `answer` e `examples` (só `examples`, se não veio do passo 3) | `submit`, `discard` |
| `:done` | `closure`, `notice`, `returns_tomorrow` | `next_session` |

- **`theme`:** o código do tema, em todos os estados. O rótulo é da tela.
- **`hint`:** `%{kind: :reminders, reminders, rule_ids}`, `%{kind: :first_words, words}` ou `%{kind: :structure, structure}`. As reticências de `*Let me…*` são da tela.
- **`answer` e cada um de `examples`:** `%{text, register, note, contractions}`. `register` é `:neutral`, `:formal` ou `:informal`, `note` é a nuance em inglês ou `nil`, e `contractions` são as que têm ficha. O `...` de uma forma aparece como está no conteúdo.
- **`marked`:** o `span` de cada achado. A resposta fica em `you`, e o `span` se procura nela, com tolerância (veja [a tela do drill](#a-tela-do-drill)).
- **`closure`:** `:correct`, `:wrong`, `:not_understood`, `:not_recognized` ou `:internal_mark`; nos três últimos, `returns_tomorrow` é `true`. `notice` é `:could_not_judge`, o aviso breve da marca interna.

**A fala do usuário:** `Session` e `View` só mostram o item e o estado num `inspect`, então podem ir para um *assign*, e os erros não trazem texto. O `test/fluency_lab/drills/privacy_test.exs` derruba um processo com a sessão no estado, no nível de log que imprime esse estado.

## A tela do drill

`FluencyLabWeb.DrillLive`, em `/drill`. Ela fala com `FluencyLab.Drills` e só lê duas coisas do `Content`: `judge_status/0`, o aviso antes de gravar, e `get_card/1`, as fichas da barra lateral, que não contam. As peças de cada estado ficam em `FluencyLabWeb.DrillComponents`, e o que se faz com o texto (trecho marcado, links de contração, riscado), em `FluencyLabWeb.DrillText`. O porquê está em [docs/08](../docs/08-construcao-do-app.md#a-tela-do-drill).

- **O trecho marcado:** o `span` se procura na fala com tolerância. Entre as palavras dele, a fala pode ter espaço, pontuação e `uh`/`um` (mas não `umbrella`, `mum` ou `uh-huh`); o apóstrofo reto casa com o curvo; e a caixa não importa. O trecho começa e termina em limite de palavra, e o que se marca é a fala como foi dita: o `span` "He work" marca "He, um, work".
- **"É a mesma frase":** uma regra só, em `FluencyLab.Drills.Phrase`, para não repetir a forma que o usuário disse, para comparar a fala com a resposta e para o riscado: a caixa e a pontuação não contam, o apóstrofo curvo vale o reto, e o hífen vale espaço (`well-known` é `well known`). No riscado, uma palavra com hífen que muda em parte é riscada ou trocada inteira.
- **A sessão desatualizada:** `{:pack_changed, _}` e `{:stale_session, _}` mostram um aviso breve e passam ao próximo item, sem gravar.

**Para testar na máquina:** no Docker, a release não julga, porque não existe `Speech` real. Aqui, o `Speech` é o falso, e a resposta é digitada.

```bash
# Da raiz do repositório. O Judge, se o do Docker não estiver de pé:
bin/mise-local exec -- sh -c 'cd python && uv run --extra judge uvicorn fluency.services.judge:app --host 127.0.0.1 --port 8001'

# Em outro terminal: o pacote no banco de desenvolvimento e o app. JUDGE_URL é opcional na porta 8001.
bin/mise-local exec -- sh -c 'cd elixir && mix content.load'
bin/mise-local exec -- sh -c 'cd elixir && JUDGE_URL=http://127.0.0.1:8001 mix phx.server'
```

Abra `http://127.0.0.1:4000/drill`. `a|b` faz as duas transcrições divergirem, e um campo vazio é não reconhecido. As tentativas ficam só no banco de desenvolvimento, em `storage/fluency_lab_dev.db`, e nunca se misturam às de voz.

**A fala fora dos logs:** o campo `answer` está em `filter_parameters` (`config/config.exs`), e `FluencyLabWeb.LogPrivacy` tira a fala do relatório de crash de um LiveView, depois de montado ou no `mount` conectado, cuja última mensagem é a do join. A fala da dica reaberta só é desenhada com o LiveView conectado, como o campo: a primeira resposta, em HTML puro, não passa pelo tradutor. Os testes estão em `test/fluency_lab_web/live/drill_privacy_test.exs`. Um novo evento que carregue a fala precisa de um parâmetro com `answer` no nome ou de uma linha nova no filtro.

**Os testes da tela** usam `FluencyLab.DrillsFixtures` (o veredito de cada texto digitado, em `scripted/2`, as tentativas e o apoio do item) e `FluencyLabWeb.DrillLiveHelpers` (abrir, responder, tocar no botão principal e ler um trecho), em `test/support/`.

**As mensagens fixas** ficam em `priv/gettext`, em `en` e `pt`. Depois de mudar uma: `mix gettext.extract --merge`, e o `test/fluency_lab_web/gettext_test.exs` falha se faltar a tradução.

## Tema

O tema fica em `assets/css/app.css`, com os valores de [`prototyping/design-system/tokens.json`](../prototyping/design-system/tokens.json), e as regras de uso, no [README do Design System](../prototyping/design-system/README.md). O `test/fluency_lab_web/design_tokens_test.exs` falha se o CSS ou as fontes divergirem. Por isso, o `mix test` precisa do repositório inteiro, não só de `elixir/`.

Em desenvolvimento, `/dev/theme` mostra todos os tokens aplicados. Fora dele, a rota não existe, e a página fica em `lib_dev/`, fora do que a release compila; o `assets/css/app.css` lê `lib_dev/` com `@source`, e o Tailwind ignora a pasta quando ela não existe, como na imagem.

| Token | Utilidade |
|---|---|
| `color-*` do daisyUI | `bg-primary`, `text-base-content` e as demais do daisyUI |
| `color-base-muted` | `text-base-muted`, `border-base-muted` |
| `result-*` | `bg-result-correct`, com o texto em `text-success-content`, e assim com as outras |
| `space-N` | `p-space-5`, `gap-space-5`, `m-space-5`; o `p-5` continua sendo o do Tailwind |
| `title-lg`, `title`, `prompt`, `body`, `body-sm`, `label`, `caption`, `ipa` | `text-title-lg` e assim por diante, já com altura de linha e peso |
| `size-touch`, `size-record` | `size-touch`, `min-h-touch`, `min-w-touch`, `size-record` |
| `width-reading`, `width-panel`, `width-nav`, `width-side` | `max-w-reading`, `max-w-panel`, `w-nav`, `w-side` |
| `radius-*` | `rounded-box`, `rounded-field`, `rounded-selector` |
| `bp-tablet`, `bp-desktop` | `md:`, `lg:` |

As cores de resultado servem de fundo de selo, com o `-content` correspondente. Como texto solto, `text-result-not-understood` fica ilegível nos dois temas.
