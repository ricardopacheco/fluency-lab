# Fluency Lab: o app

O app Phoenix do Fluency Lab. Como rodar localmente e com Docker está no [README da raiz](../README.md), e as decisões de construção, em [`docs/08`](../docs/08-construcao-do-app.md).

O `AGENTS.md` veio do gerador do Phoenix (`mix phx.new`) e traz as convenções do framework.

## Judge

`FluencyLab.Judge` fala com o serviço de julgamento, pelo contrato [`data/contracts/judge/v1.json`](../data/contracts/judge/v1.json). O endereço vem de `JUDGE_URL`, e o padrão é `http://127.0.0.1:8001`. Nos testes, a implementação é o `FluencyLab.Judge.Mock` (Mox), e `FluencyLab.JudgeContract` traz o que cada exemplo do contrato deve devolver.

| Função | Sucesso | Erros |
|---|---|---|
| `judge(item_id, answer, pack)` | `{:ok, %Verdict{result, hits, review, pack_version, content_sha256}}` | `:no_pack`, `{:unavailable, motivo}`, `:unknown_item`, `:answer_too_long`, `:answer_not_speech`, `:invalid_request`, `{:pack_mismatch, %{expected, got}}`, `:out_of_contract` |
| `health()` | `{:ok, %Status{}}` | `{:no_pack, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |
| `reload()` | `{:ok, %Status{}}` | `{:rejected, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |

- **`pack`** é o pacote que o app carregou, `%{version, content_sha256}`, de `Content.Load.pack/1`. Toda resposta de outro pacote, pela versão ou pelo `content_sha256`, vira `:pack_mismatch`, mesmo um 404, e nenhum veredito é entregue (regra 8 da carga, [docs/03](../docs/03-requisitos-do-app.md)). `expected` e `got` trazem os dois valores, e `Verdict.pack/1` e `Status.pack/1` dão o pacote de um veredito e do serviço.
- **`content_sha256`** vem em toda resposta, junto de `pack_version`, e os dois são `nil` juntos, sem pacote. Faltar um, ou vir só um, é `:out_of_contract`.
- **Valores:** `result` é `:certo`, `:errado` ou `:nao_reconhecido`; `review` é uma lista de `:conflito`, `:lacuna_aberta`, `:reticencias` e `:nao_reconhecido`. Valor desconhecido vira `:out_of_contract`, e nunca um átomo novo ou um veredito parcial. As marcas `:too_long` e `:not_speech` também são motivos de `review`, mas são do app (veja [Drills](#drills)): o serviço que mandar uma delas responde fora do contrato.
- **A resposta que o serviço não confere:** `:answer_too_long` é o 413 ou o 422 `string_too_long` em `answer`; `:answer_not_speech` é o 422 `value_error` em `answer`, a "palavra" acima de `word_max_chars`. O `msg` é texto livre e não entra na conta. Os outros 422 são `:invalid_request`.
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

`FluencyLab.Speech` devolve as duas transcrições de um envio. A implementação vem da configuração: `Speech.Fake` em desenvolvimento e nos testes, e `Speech.NotConfigured` na release. O cliente do serviço de transcrição, `Speech.HTTP`, segue o contrato [`data/contracts/speech/v1.json`](../data/contracts/speech/v1.json), mas nenhum ambiente o usa até a fatia 2a, a do botão de gravar ([docs/07](../docs/07-pontos-em-aberto.md), item 62). O falso fica em `lib_dev/`, fora do que a release compila.

| Função | Sucesso | Erros |
|---|---|---|
| `transcribe({:typed, texto})`, `transcribe({:audio, %Audio{}})` | `{:ok, %Transcription{}}` | Abaixo |
| `input_mode()` | `:typed` no falso, `:audio` no cliente HTTP e `:none` na release: o que a tela pode oferecer | |
| `health()` | `{:ok, %Status{}}` | `:not_configured`, `{:not_ready, %Status{status, problems}}`, `{:unavailable, motivo}`, `:fake_speech_refused`, `:out_of_contract` |
| `fake_allowed?()` | `true` só com `allow_fake_speech: true`, que existe só em `config/dev.exs` e `config/test.exs` | |

- **`%FluencyLab.Audio{flac, duration_ms}`:** o FLAC da tentativa, 16 kHz, mono e 16 bits. `Audio.from_flac/1` lê a duração do STREAMINFO, em ms, arredondada para baixo, como o serviço; sem ela, `{:error, :invalid_audio}`. Nesta fatia, só embrulha o FLAC pronto: a codificação vem na 2a.
- **`%Transcription{}`:** `origin` (`:local` ou `:fake`), `display` e `proof`, cada um um `%Transcript{model, text, words, time_step_ms}`, com as palavras em `%Word{word, start_ms, end_ms}`, e, do serviço, `audio` (`%{duration_ms, samples_sha256}`), `speech_code_sha256`, `config_sha256` e `timing_ms` (`%{decode, queue, display, proof, total}`). O texto digitado do falso não tem palavras nem tempos: `words`, `time_step_ms` e o que só o serviço dá ficam `nil`.
- **`%Status{}`:** `status` (`:ok`, `:loading` ou `:unavailable`), `origin`, `config_sha256` e `models` (`%{display: %{model, time_step_ms}, proof: ...}`), `nil` antes de o motor carregar, `speech_code_sha256`, `limits` (`%{max_duration_ms, body_max_bytes}`) e `problems`, só em `:unavailable`.
- **No falso,** `a|b` dá a transcrição de exibição `a` e a de prova `b`, com os espaços em volta tirados.

**Os erros de `transcribe/1`** são só átomos, sem nada do áudio nem do texto:

| Erro | Quando |
|---|---|
| `:not_configured` | Sem `Speech`, na release |
| `:invalid_input` | A entrada não é a desta implementação: o texto no cliente HTTP, o áudio no falso |
| `{:unavailable, motivo}` | O serviço não respondeu: fora do ar ou estourou o tempo |
| `{:not_ready, :loading \| :unavailable}` | O 503: o motor ainda carrega ou não carregou. `health()` traz os `problems`. |
| `{:invalid_audio, motivo}` | O 422 do áudio: `:not_flac`, `:sample_rate`, `:channels`, `:bits_per_sample`, `:unknown_length`, `:corrupt` ou `:md5_mismatch` |
| `:audio_too_long` | O 422 da duração acima do limite do serviço |
| `:body_too_large`, `:unsupported_media_type` | O 413 e o 415: o pedido saiu errado. O cliente não os provoca. |
| `{:invalid_fake_transcript, motivo}` | Só no serviço roteirizado: `:missing`, `:not_base64url`, `:not_json` ou `:fields` |
| `:transcription_failed` | O 500: o motor falhou |
| `:fake_speech_refused` | O serviço é o falso (`origin: "fake"`), e a instalação não aceita a transcrição falsa |
| `:out_of_contract` | A resposta não segue o contrato, inclusive com um valor desconhecido |

- **O pedido** é o FLAC cru no corpo, com `content-type: audio/flac` e `Content-Length`, sem o item nem a resposta esperada: uma pista puxaria a transcrição para a forma certa.
- **O que o cliente confere na resposta:** a regra das palavras do contrato (em ordem, sem sobreposição, entre 0 e a duração, e `text` igual às palavras juntadas por um espaço) e a duração, que precisa ser a do áudio enviado. Campo novo é compatível e fica de fora.
- **A origem falsa:** o cliente recusa `origin: "fake"`, na transcrição e na saúde, sem `fake_allowed?()`. Assim, uma release apontada para o serviço falso nunca grava tentativa. O `Attempts` confere a mesma permissão.
- **Sem retentativa**, nem no `GET`, e sem redirecionamento, como o `Judge`.
- **O endereço** vem de `SPEECH_URL`, e o padrão é `http://127.0.0.1:8002`, a porta do serviço roteirizado nesta máquina.

**A fala do usuário não vai para log, erro nem `inspect`.** O `%Audio{}` mostra só a duração; o `%Transcription{}`, só a origem; o `%Transcript{}`, só `time_step_ms`, porque o nome do modelo é texto livre do serviço; e o `%Word{}`, só os tempos. O cliente não usa o `Logger` nem levanta exceção com o áudio ou o texto. O `test/fluency_lab/speech/privacy_test.exs` confere com um serviço que devolve a fala em todos os campos.

**Tempos** (estimativas do Claude, a medir no Dell na fatia 5):

| Tempo | Valor | De onde vem |
|---|---|---|
| Conexão | 500 ms | O mesmo do `Judge`: o serviço fica na mesma máquina ou na rede de casa |
| Saúde | 500 ms | Idem |
| Transcrição | 3 s mais metade da duração do áudio: 7 s de fala dão 6,5 s, e 60 s dão 33 s | O [docs/05](../docs/05-arquitetura.md) estima de 0,4 a 1 s por transcrição. As duas transcrições a até 0,25 do tempo real cada, no processador do Dell, é estimativa. `Speech.HTTP.transcribe_timeout/1` faz a conta. |

**Os testes:** `FluencyLab.SpeechContract`, em `test/support/`, traz o que cada exemplo do contrato deve devolver, e as fixtures do contrato (`data/contracts/speech/fixtures/`), todas sintéticas, silêncio ou senoide, nunca voz. Os exemplos passam pelo cliente com um `plug` e pela fachada com o `Speech.Mock` (Mox), e um teste compara os `fields` do contrato com os structs. Os de `:integration` rodam os exemplos do estado `ready` contra o serviço roteirizado, em `SPEECH_URL`; os de carregando, indisponível e falhando ficam no `plug`. O texto de cada transcrição vai no cabeçalho `X-Fake-Transcript`, que o cliente nunca manda sozinho: os testes o passam nas opções do `Req`, com `SpeechContract.fake_header(display, proof)`, que é `%{display: d, proof: p} |> Jason.encode!() |> Base.url_encode64(padding: false)`.

O `mix test --include integration` roda os do `Judge` e os da transcrição juntos, então pede os dois serviços de pé: o `Judge` na 8001, com o pacote do disco, e o roteirizado na 8002.

```bash
# Da raiz do repositório: o serviço roteirizado, na porta 8002.
bin/mise-local exec -- sh -c 'cd python && SPEECH_ENGINE=scripted uv run --extra speech uvicorn fluency.services.speech:app --host 127.0.0.1 --port 8002'
```

## Drills

`FluencyLab.Drills` conduz o drill, e `FluencyLab.Drills.Session`, pura, decide o fluxo ([docs/08](../docs/08-construcao-do-app.md#organização-de-drills-e-speech)). Cada função que muda algo recebe a sessão e devolve a próxima; num erro, a sessão continua sendo a que quem chama já tem.

| Função | Devolve |
|---|---|
| `queue(opts)` | `%{items: [id], done: n, total: n}`: a fila do dia, para o progresso (*19 / 25*). O item parado na dica vem na frente e não entra em `done`. |
| `next_session(opts)` | `{:ok, %Session{}}`, `:finished` quando a fila acaba, ou `{:error, :no_pack}`. A fila e a abertura leem o banco numa transação, que no WAL do SQLite vê um instante só: uma carga no meio não faz o item escolhido virar `:unknown_item` ou `:retired_item`. |
| `start(item_id, opts)` | `{:ok, %Session{}}` ou o erro `:no_pack`, `:unknown_item` ou `:retired_item`. Se o item parou na dica hoje, a sessão reabre em `:hint`, sem gravar nada; senão, em `:prompt`. A sessão guarda o pacote (`pack`), o dia (`day`) e a última tentativa do item nele (`seen_attempt_id`). |
| `input_mode()` | `:typed`, `:audio` ou `:none`, de `Speech.input_mode/0`. Hoje a tela só trata `:typed` e `:none`: o `:audio` entra com o botão de gravar, na fatia 2a. |
| `practiced_in_theme(session, limite)` | As respostas destacadas de outros itens do mesmo tema já praticados, para a barra lateral. O limite padrão é 3. |
| `view(session)` | `%Session.View{}`, o que a tela mostra agora |
| `submit(session, entrada, opts)` | `{:ok, próxima}` ou o erro abaixo. A entrada é a de `Speech.transcribe/1`: `{:typed, texto}` ou `{:audio, %Audio{}}`. `self_corrected: true` é o campo do detector, por enquanto. |
| `discard(session, opts)` | `{:ok, session}`, com o descarte contado, ou `{:error, {:invalid_event, estado} \| {:record, motivo}}` |
| `advance(session)` | `{:ok, próxima}` no botão *Next* ou *Say it out loud*, ou `{:error, {:invalid_event, estado}}` |
| `open_pt(session, opts)` | `{:ok, [rule_pt]}`, vazio numa dica sem regra, com `:pt_opened` registrado uma vez por tentativa. Fora da dica, `{:error, {:invalid_event, estado}}`; os outros erros são os de `Attempts.record_support/3`, como `:unknown_attempt` e `{:database, mensagem}`. |
| `open_card(session, contração, opts)` | `{:ok, %Card{}}`, com `:card_opened` registrado, ou o erro `:no_feedback`, sem tentativa na tela, ou um de `Attempts.record_support/3`: `:unknown_card`, `:unknown_attempt` ou `{:database, mensagem}`. Na barra lateral, a tela chama `Content.get_card/1`, que não registra. |

Todas aceitam `now:`, um instante em UTC, para os testes.

**Os erros de `submit/3`:**

| Erro | O que quer dizer | O que a tela faz |
|---|---|---|
| `{:judge, motivo}` | O `Judge` não julgou: `:no_pack`, `{:unavailable, _}`, `{:pack_mismatch, _}` e os demais, menos `:answer_too_long` e `:answer_not_speech`, que viram não reconhecida (abaixo). `:invalid_request` é defeito do pedido e deixa uma linha de log, com o item e sem o texto. Nada foi gravado (regra 8). | Avisa e deixa repetir com a mesma sessão |
| `{:speech, motivo}` | Sem transcrição, com um erro de `Speech.transcribe/1`. Na release, `:not_configured`. Nada foi gravado. | Avisa |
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
| `:not_recognized` | `you`, `hint`, `unchecked` | `submit`, `discard` |
| `:self_corrected` | `you` | `submit`, `discard` |
| `:correct` | `you`, `answer`, `examples` | `advance` para `:done` |
| `:answer` | `you`, `marked`, `opens_cards`, `answer`, `examples`, `rules`, com `%{id, title, reminder, rule_en, wrong}` | `advance` para `:training` |
| `:not_understood`, `:not_recognized_again` | `examples`; na segunda, também `unchecked` | `advance` para `:training` |
| `:training` | `answer` e `examples` (só `examples`, se não veio do passo 3) | `submit`, `discard` |
| `:done` | `closure`, `notice`, `returns_tomorrow` | `next_session` |

- **`theme`:** o código do tema, em todos os estados. O rótulo é da tela.
- **`hint`:** `%{kind: :reminders, reminders, rule_ids}`, `%{kind: :first_words, words}` ou `%{kind: :structure, structure}`. As reticências de `*Let me…*` são da tela.
- **`answer` e cada um de `examples`:** `%{text, register, note, contractions}`. `register` é `:neutral`, `:formal` ou `:informal`, `note` é a nuance em inglês ou `nil`, e `contractions` são as que têm ficha. O `...` de uma forma aparece como está no conteúdo.
- **`marked`:** o `span` de cada achado. A resposta fica em `you`, e o `span` se procura nela, com tolerância (veja [a tela do drill](#a-tela-do-drill)).
- **`closure`:** `:correct`, `:wrong`, `:not_understood`, `:not_recognized` ou `:internal_mark`; nos três últimos, `returns_tomorrow` é `true`. `notice` é `:could_not_judge`, o aviso breve da marca interna.
- **`unchecked`:** por que a resposta não deu para conferir, `:too_long` ou `:not_speech`, ou `nil` (veja abaixo). A tela mostra a mensagem própria no cartão de não reconhecida.

**A resposta que não dá para conferir** ([docs/03](../docs/03-requisitos-do-app.md), "Gravação"; docs/07, item 62):

| Erro do `Judge` | Marca | Mensagem na tela |
|---|---|---|
| `:answer_too_long`: a resposta passou de `answer_max_chars` | `:too_long` | *Too long to check. Answer in one or two sentences.* |
| `:answer_not_speech`: uma "palavra" passou de `word_max_chars` | `:not_speech` | *We couldn't check that answer. Please try again.* |

- **Vira não reconhecida,** com o pacote da sessão e `review: [:nao_reconhecido, marca]`, por `Judge.Verdict.unchecked/2`, e segue o fluxo de toda não reconhecida: a dica na primeira, os bons exemplos na segunda e a marca interna depois de um erro, com o aviso breve de sempre.
- **Por transcrição:** se só uma passou do limite, as duas divergem, e vale o pedido de repetição.
- **A marca vai para os motivos de revisão** da tentativa, na coluna `review`. As duas marcas são definidas num lugar só, `Judge.Verdict` (`unchecked_reasons/0` e `review_reasons/0`), que também dá a lista do `Ecto.Enum` da coluna e da conferência do `Attempts`. A coluna não tem `CHECK` no banco, e o `Ecto.Enum` recusa um valor fora da lista ao gravar e ao ler.
- **O PT** traduz a mensagem, com as outras do cartão.
- **Para ver na máquina:** digite mais de 1.000 caracteres ou uma palavra com mais de 64. O falso manda o texto ao `Judge`, que o recusa como recusaria a transcrição.

**A fala do usuário:** `Session` e `View` só mostram o item e o estado num `inspect`, então podem ir para um *assign*, e os erros não trazem texto. O `test/fluency_lab/drills/privacy_test.exs` derruba um processo com a sessão no estado, no nível de log que imprime esse estado.

**Até a fatia 2a,** a tentativa grava só os textos das transcrições, a origem e o modelo, em `speech_model`: o nome, quando os dois são o mesmo, ou `exibição+prova`. As palavras, os tempos e os modelos em tabela entram com a migração da 2a.

## A tela do drill

`FluencyLabWeb.DrillLive`, em `/drill`. Ela fala com `FluencyLab.Drills` e só lê duas coisas do `Content`: `judge_status/0`, o aviso antes de gravar, e `get_card/1`, as fichas da barra lateral, que não contam. As peças de cada estado ficam em `FluencyLabWeb.DrillComponents`, e o que se faz com o texto (trecho marcado, links de contração, riscado), em `FluencyLabWeb.DrillText`. O porquê está em [docs/08](../docs/08-construcao-do-app.md#a-tela-do-drill).

- **O trecho marcado:** o `span` se procura na fala com tolerância. Entre as palavras dele, a fala pode ter espaço, pontuação e `uh`/`um` (mas não `umbrella`, `mum` ou `uh-huh`); o apóstrofo reto casa com o curvo; e a caixa não importa. O trecho começa e termina em limite de palavra, e o que se marca é a fala como foi dita: o `span` "He work" marca "He, um, work".
- **"É a mesma frase":** uma regra só, em `FluencyLab.Drills.Phrase`, para não repetir a forma que o usuário disse, para comparar a fala com a resposta e para o riscado: a caixa e a pontuação não contam, o apóstrofo curvo vale o reto, e o hífen vale espaço (`well-known` é `well known`). No riscado, uma palavra com hífen que muda em parte é riscada ou trocada inteira.
- **A sessão desatualizada:** `{:pack_changed, _}` e `{:stale_session, _}` mostram um aviso breve e passam ao próximo item, sem gravar.

**Para testar na máquina:** no Docker, a release não julga, porque o `Speech` real só entra na fatia 2a. Aqui, o `Speech` é o falso, e a resposta é digitada.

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
