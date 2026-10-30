# RecordButton

Botão grande de gravar: um toque começa, outro termina, e depois a pessoa envia ou descarta.

- **O consumidor fornece:** o estado (`idle`, `recording`, `review`), o tempo gravado e as ações de enviar e descartar.
- **Quando usar:** só no drill e na repetição em voz alta. É o único botão de gravar na tela.
- **Faça:** deixe no alcance do polegar no celular. Mantenha o texto ao lado do ícone.
- **Não faça:** não detecte o fim da fala sozinho. Não use `color-error` no estado de gravação, porque vermelho é resultado errado.
- **Depois de gravar:** `Listen`, `Try again` e `Send` ficam na mesma linha e só quebram em tela muito estreita. `Try again` apaga a gravação na hora.
