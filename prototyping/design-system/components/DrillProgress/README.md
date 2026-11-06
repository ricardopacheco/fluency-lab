# DrillProgress

Barra de progresso da sessão, com a contagem ao lado.

- **O consumidor fornece:** os itens feitos e o total.
- **Faça:** deixe no topo do drill, sem competir com a pista.
- **Não faça:** não mostre nota nessa tela, para não pressionar.

## Variante: o envio da gravação

A mesma barra mostra o envio de uma gravação, abaixo dos botões do RecordButton (usuário, 2026-11-06).

- **O consumidor fornece:** o progresso do upload, de 0 a 100, ou nada, depois que o upload termina.
- **Ocupa a largura toda,** sem a contagem.
- **Primeiro, o upload, com o valor. Depois, corre sem número** (`fl-progress__bar--wait`) até o resultado, porque a parte demorada é a transcrição, e não o envio.
- **Para o leitor de tela,** nas duas fases: *Checking your answer…*.
- **Com o movimento reduzido,** a barra sem número fica parada, cheia e esmaecida.
