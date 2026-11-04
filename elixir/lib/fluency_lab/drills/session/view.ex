defmodule FluencyLab.Drills.Session.View do
  @moduledoc """
  O que a tela mostra num estado da sessão, sempre com texto de conteúdo revisado ou com o que o usuário
  disse. As mensagens fixas não ficam aqui: a tela as escolhe por `state`, `type` e `hint.kind`.

  | Campo | O que é | Em que estados |
  |---|---|---|
  | `state`, `item_id`, `type`, `theme`, `prompt` | O estado, o item, o tema e a pista (`pt`; `from` e `cue`; `question`; `situation_pt`) | Todos |
  | `you` | A transcrição de exibição | `:hint`, `:not_recognized`, `:self_corrected`, `:correct`, `:answer` |
  | `you_contractions` | As contrações de `you` que têm ficha | Os mesmos |
  | `marked` | Os trechos marcados: o `span` de cada achado, nunca `start` e `end` | `:hint`, `:answer` |
  | `hint` | A dica: `%{kind: :reminders, reminders, rule_ids}`, `%{kind: :first_words, words}` ou `%{kind: :structure, structure}` | `:hint`, `:not_recognized` |
  | `opens_cards` | As fichas da regra fixa ligada à P-CONTRACTIONS (docs/03) | `:hint`, `:answer` |
  | `repeat` | `%{request: n, limit: m}`, para "Request n of m" | `:say_again` |
  | `answer` | A resposta destacada (um exemplo) | `:correct`, `:answer`, `:training` depois do passo 3 |
  | `examples` | Os bons exemplos: `%{text, register, note, contractions}` | `:correct`, `:answer`, `:not_understood`, `:not_recognized_again`, `:training` |
  | `rules` | A regra curta: `%{id, title, reminder, rule_en, wrong}`, com os pares `%{"wrong", "right"}` | `:answer` |
  | `unchecked` | Por que a resposta não deu para conferir: `:too_long`, `:not_speech` ou `nil` (docs/03, "Gravação") | `:not_recognized`, `:not_recognized_again` |
  | `closure` | Como o item termina: `:correct`, `:wrong`, `:not_understood`, `:not_recognized`, `:internal_mark` | Assim que se sabe |
  | `returns_tomorrow` | O item só volta amanhã | Junto com `closure` |
  | `notice` | `:could_not_judge`, o aviso breve da marca interna | `:done` |

  Como `FluencyLab.Drills.Session`, fica fora do `inspect`, porque carrega o que o usuário disse e pode
  parar num *assign*.
  """

  @derive {Inspect, only: [:item_id, :state]}
  defstruct [
    :state,
    :item_id,
    :type,
    :theme,
    :prompt,
    :you,
    :hint,
    :repeat,
    :answer,
    :closure,
    :notice,
    :unchecked,
    you_contractions: [],
    marked: [],
    opens_cards: [],
    examples: [],
    rules: [],
    returns_tomorrow: false
  ]

  @type t :: %__MODULE__{}
end
