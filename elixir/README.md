# Fluency Lab: o app

O app Phoenix do Fluency Lab. Como rodar localmente e com Docker está no [README da raiz](../README.md), e as decisões de construção, em [`docs/08`](../docs/08-construcao-do-app.md).

O `AGENTS.md` veio do gerador do Phoenix (`mix phx.new`) e traz as convenções do framework.

## Judge

`FluencyLab.Judge` fala com o serviço de julgamento, pelo contrato [`data/contracts/judge/v1.json`](../data/contracts/judge/v1.json). O endereço vem de `JUDGE_URL`, e o padrão é `http://127.0.0.1:8001`. Nos testes, a implementação é o `FluencyLab.Judge.Mock` (Mox), e `FluencyLab.JudgeContract` traz o que cada exemplo do contrato deve devolver.

| Função | Sucesso | Erros |
|---|---|---|
| `judge(item_id, answer, pack_version)` | `{:ok, %Verdict{result, hits, review, pack_version}}` | `:no_pack`, `{:unavailable, motivo}`, `:unknown_item`, `:answer_too_long`, `:invalid_request`, `{:pack_mismatch, %{expected, got}}`, `:out_of_contract` |
| `health()` | `{:ok, %Status{}}` | `{:no_pack, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |
| `reload()` | `{:ok, %Status{}}` | `{:rejected, %Status{problems}}`, `{:unavailable, motivo}`, `:out_of_contract` |

- **`pack_version`** é a versão que o app carregou. Toda resposta com outra versão vira `:pack_mismatch`, mesmo um 404, e nenhum veredito é entregue (regra 8 da carga, [docs/03](../docs/03-requisitos-do-app.md)).
- **Valores:** `result` é `:certo`, `:errado` ou `:nao_reconhecido`; `review` é uma lista de `:conflito`, `:lacuna_aberta`, `:reticencias` e `:nao_reconhecido`. Valor desconhecido vira `:out_of_contract`, e nunca um átomo novo ou um veredito parcial.
- **Marcar um achado na tela:** use `hit.span`. `start` e `end` contam na resposta sem hesitações, e não no que foi dito.
- **Sem retentativa**, nem no `GET`. Para saber por que está sem pacote, chame `health()`.

**A resposta do usuário não vai para log, erro nem `inspect`.** O cliente não usa o `Logger`, os erros só carregam átomos e versões conferidas, o `hit.span` fica fora do `inspect` e o cliente não levanta exceção com a resposta. O `test/fluency_lab/judge/privacy_test.exs` confere com um serviço que devolve a resposta em todos os campos. Quem guarda a resposta, como num *assign* do LiveView, precisa cuidar do mesmo.

**Tempos** (proposta do Claude; medidos com o serviço na máquina de desenvolvimento, em 2026-10-31):

| Tempo | Valor | De onde vem |
|---|---|---|
| Julgar e saúde | 500 ms | O pior caso do serviço é de cerca de 26 ms ([`data/README.md`](../data/README.md)). Pelo cliente, a resposta de 999 caracteres levou até 10 ms, e o julgamento durante recargas seguidas, até 123 ms. A folga é uma estimativa, para o Dell e para a recarga. |
| Recarga | 5 s | Levou até 171 ms. A folga, de cerca de 30 vezes, é uma estimativa, porque o pacote vai crescer. |
| Conexão | 500 ms | Estimativa: o serviço fica na mesma máquina ou na rede de casa. |

Os testes de `:integration` usam `JUDGE_STATE` para saber em que estado o serviço está: `loaded` (o padrão), `no_pack` ou `current_altered`, como no contrato.

## Content

`FluencyLab.Content` guarda o pacote de conteúdo no banco, pelas regras da carga ([docs/03](../docs/03-requisitos-do-app.md#conteúdo)). O motivo do esquema e as recusas estão em [docs/08](../docs/08-construcao-do-app.md#carga-do-pacote).

| Função | Devolve |
|---|---|
| `load_pack(path, opts)` | `{:ok, %{status: :loaded \| :unchanged, load: %Load{}}}`, ou o erro `{:refused, problemas}`, `{:older_pack, %{pack, loaded}}` ou `{:database, mensagem}`. Os dois argumentos são opcionais: sem `path`, usa `CONTENT_PACK`, e `allow_older: true` aceita um pacote mais antigo. |
| `current_load()` | A carga em uso: `version`, `git_commit`, `item_count`, `rule_count`, `card_count`, `linter_count`, `contractions_key_pt`, `contractions_key_en` e `changes`. `nil` antes da primeira. |
| `current_version()` | A versão em uso, a que `Judge.judge/3` recebe |
| `get_item(id)` | `%Item{type, retired_load_id, current_version: %ItemVersion{}}`, mesmo aposentado |
| `get_item_version(id)` | A versão exata que uma tentativa praticou |
| `list_active_items()` | Os itens ativos, por ID, com a versão atual |
| `get_rule(id)`, `get_card(contraction)` | A regra e a ficha, mesmo aposentadas |
| `list_active_cards()` | As fichas ativas |
| `judge_status()` | `{:ok, versão}` ou `{:error, {:different_version, %{loaded, judge}} \| {:no_pack, problemas} \| {:unavailable, motivo} \| :out_of_contract}` (regra 8). Não chama o `reload`. |

- **`%ItemVersion{}`:** `number`, `theme`, `cefr`, `ai_generated`, `prompt`, `accepted`, `frames`, `model_answer`, `structure`, `examples`, `linters_off`, `rule_ids`, `registers`, `notes` e `source`, como no [formato do item](../data/README.md#itemsjsonl). A licença sai de `ItemVersion.license/1`.
- **`type`** é `:cue_pt`, `:transform`, `:frame` ou `:chunk`. Os JSONs têm chaves em string, e `changes` também: `load.changes["items"]["retired"]`.
- **As fatias seguintes:** a repetição espaçada fica ligada a `item.id`.

**O comando:**

```bash
mix content.load [--path PASTA] [--allow-older]
bin/fluency_lab eval 'FluencyLab.Release.load_content()'     # ou load_content(path: "...", allow_older: true)
```

Os dois sobem só o banco, rodam as migrações que faltarem, carregam e comparam com o `Judge`. Pacote recusado sai com o código 1; `Judge` noutra versão ou fora do ar só gera um aviso, sem desfazer a carga, e o comando nunca chama o `reload`.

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
| `record_attempt(attrs, opts)` | `{:ok, %Attempt{}}` ou o erro `:fake_speech_refused`, `{:invalid, campos}`, `:no_pack`, `:unknown_item`, `:retired_item`, `{:pack_mismatch, %{expected, got}}` ou `{:database, mensagem}` |
| `record_support(attempt_id, kind, opts)` | `{:ok, %SupportEvent{}}` ou o erro `:unknown_attempt`, `:unknown_card`, `{:invalid, campos}` ou `{:database, mensagem}`. `kind` é `:hint_shown`, `:examples_seen`, `:pt_opened` ou `:card_opened`, este com `card: "I'm"`. |
| `record_discard(item_id, opts)` | `{:ok, %Discard{}}` ou o erro `:unknown_item` ou `{:database, mensagem}` |
| `today(opts)` | A data local de agora, a mesma que a gravação usaria |
| `day_score(item_id, date)` | A nota do item no dia, ou `nil` sem tentativa que conte, o que é diferente de 0 |
| `day_scores(date)` | `%{item_id => nota}`, só dos itens com nota |
| `day_average(date)` | A média das notas dos itens no dia, para a tela Hoje, ou `nil` |
| `counted_item_ids(date)` | Um `MapSet` com os itens que já contaram no dia, os que o drill pula |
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
- **Versões iguais:** os dois vereditos precisam ser da versão carregada agora. Se uma carga passou no meio, a gravação recusa com `:pack_mismatch`, e nada entra.
- **A barra lateral não conta:** o que se abre nela simplesmente não chama `record_support/3`.
- **`counted_item_ids/1` só traz o que contou.** O item que terminou o dia sem nenhuma tentativa contada fica de fora, e [docs/03](../docs/03-requisitos-do-app.md#fluxo-de-correção) diz que ele volta no dia seguinte: quem monta a fila precisa cuidar disso.
- **A fala do usuário:** o `Attempt` e o `Transcripts` escondem as transcrições e os `span` no `inspect`, e nada aqui os registra em log. Os testes estão em `test/fluency_lab/attempts/privacy_test.exs`. Quem guarda o `Attempt` ou os textos num *assign* precisa cuidar do mesmo.
- **Tentativa digitada:** só em desenvolvimento e nos testes, e um banco nunca mistura origens.

**O fuso:** `APP_TIMEZONE`, um nome da base IANA. Na máquina, o padrão é `America/Sao_Paulo`; na release, a variável é obrigatória, e um nome inválido impede a subida ([docs/08](../docs/08-construcao-do-app.md#o-fuso)).

## Tema

O tema fica em `assets/css/app.css`, com os valores de [`prototyping/design-system/tokens.json`](../prototyping/design-system/tokens.json), e as regras de uso, no [README do Design System](../prototyping/design-system/README.md). O `test/fluency_lab_web/design_tokens_test.exs` falha se o CSS ou as fontes divergirem. Por isso, o `mix test` precisa do repositório inteiro, não só de `elixir/`.

Em desenvolvimento, `/dev/theme` mostra todos os tokens aplicados. Fora dele, a rota não existe.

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
