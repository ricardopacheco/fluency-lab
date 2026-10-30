Fluency Lab é um app de prática de fala em inglês, na rede de casa, para uma pessoa só. Ele ensina e guia; as métricas só orientam. O design serve à prática: a próxima fala é sempre o foco.

## Conteúdo

- Escreva a interface em inglês. O botão PT abre a tradução de mensagens e explicações. O português aparece direto só nas pistas de PT → EN e nas situações da frase-ponte.
- Fale como uma pessoa falaria: *Sorry, could you say that again?*
- Use frases curtas, sem exclamação, sem emoji e sem comemoração. Não há sequência de dias, pontos para ganhar ou pressão, porque o estudo não tem prazo.
- Chame de bons exemplos, nunca de "respostas aceitas".
- Em dicas e fichas, use só texto da biblioteca de regras e das fichas revisadas. Não escreva dica nova na tela.
- Marque dado de exemplo como `Example data` nos protótipos.

## Cor

- A paleta é o par oficial Dracula e Alucard, nos nomes de token do daisyUI 5 (`color-base-100`, `color-primary` e os demais). Tokens em `tokens.json` viram as mesmas variáveis no tema do app.
- Use `color-base-100` na página e `color-base-200` nos cartões. Use `color-base-content` no texto e `color-base-muted` no texto de apoio.
- Use `color-primary` só no botão de gravar, na ação principal, no foco e nas marcas de gráfico. Ele é roxo para não se confundir com nenhum resultado.
- Use `color-secondary` nos links discretos.
- Reserve as cinco cores `result-*` para os resultados. Elas nunca decoram nem marcam categoria. Cada uma vem com ícone e rótulo:

| Resultado | Token | Ícone |
|---|---|---|
| Certo | `result-correct` | `check` |
| Errado | `result-wrong` | `x-mark` |
| Não reconhecido | `result-unrecognized` | `question-mark-circle` |
| Pedido de repetição | `result-repeat` | `arrow-path` |
| Não entendido | `result-not-understood` | `speaker-x-mark` |

- O verde e o vermelho são os originais, por enquanto. Como têm brilho parecido no tema claro, nunca dependa só da cor.
- O app segue o tema do sistema, com troca manual em `ThemeToggle`, no rodapé do menu.

## Tipografia

- Use a Fira Sans em tudo, inclusive no IPA. Os três pesos têm todos os caracteres de IPA usados nas fichas.
- Use `prompt` na pista, `body` nas respostas e dicas, e `ipa` nas transcrições.
- Não use itálico em nenhum lugar: o *a* itálico se parece com o *ɑ*, e no IPA são sons diferentes.

## Layout responsivo

- O app é totalmente responsivo. Desenhe para a largura, nunca para um aparelho.
- **Celular:** abaixo de `bp-tablet`, uma coluna, margem `space-4` e o botão de gravar no alcance do polegar.
- **Tablet:** de `bp-tablet` a `bp-desktop`, margem `space-5` e até duas colunas nas telas de acompanhamento.
- **Desktop:** a partir de `bp-desktop`, margem `space-6`.
- Limite o drill e as fichas a `width-reading`, e as telas de acompanhamento a `width-panel`.
- Nenhum alvo de toque fica abaixo de `size-touch`.
- O drill funciona igual nas três larguras: a mesma coluna, com o botão de gravar embaixo. Sem atalhos de teclado, por enquanto.
- Do tablet para cima, botões que dividiriam uma linha inteira ficam com o tamanho do texto, como em `CardAudioReview`.

## Navegação e barra lateral

- Use `NavSidebar` em todas as telas, menos no drill. Ele fica visível a partir de `bp-desktop` e abre como gaveta abaixo disso.
- `SidePanel` é só complemento, com largura `width-side`. Ele nunca entrega a resposta: na pista e no passo 1, mostra só o tema.
- Dê preferência a dados que já existem: regras, fichas e o histórico de tentativas.

## Registro

- Marque cada bom exemplo como `Formal`, `Neutral` ou `Informal`, em texto, sem cor. O registro vem da lista revisada, nunca da IA local.
- Mostre o rótulo também em `Neutral`. Ao passar o mouse ou tocar, um popover explica o critério.
- A resposta destacada é sempre `Neutral`. Frases com nuance trazem uma nota curta, da lista revisada.

## Forma e profundidade

- Use `radius-box` nos cartões, `radius-field` em botões e selos.
- Separe por tom de fundo. Não use sombra (`depth` é 0).
- O foco de teclado é um contorno sólido de 2px em `color-primary`, afastado 2px.

## Movimento

- Só o estado de gravação pulsa, e fica parado com `prefers-reduced-motion`.

## Ícones

- Use os Heroicons 2, no estilo `outline` de 24px, com traço de 1,5px. Não desenhe ícone próprio.
- Gravar é `microphone`, parar é `stop`, enviar é `paper-airplane`, tentar de novo é `trash` e tocar é `play`.
- No menu: `home`, `microphone`, `language`, `book-open`, `chart-bar`, `flag` e `cog-6-tooth`; `bars-3` abre a gaveta.
- Ícone colorido só herda a cor do texto ao lado (`currentColor`).

## Gráficos

- Uma série em `color-primary`, um eixo só e grade discreta em `color-base-300`.
- Valores e rótulos usam os tokens de texto. Toque e foco mostram o valor, e a tabela fica disponível.
