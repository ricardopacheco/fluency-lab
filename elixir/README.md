# Fluency Lab: o app

O app Phoenix do Fluency Lab. Como rodar localmente e com Docker está no [README da raiz](../README.md), e as decisões de construção, em [`docs/08`](../docs/08-construcao-do-app.md).

O `AGENTS.md` veio do gerador do Phoenix (`mix phx.new`) e traz as convenções do framework.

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
