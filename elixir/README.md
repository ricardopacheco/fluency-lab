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
