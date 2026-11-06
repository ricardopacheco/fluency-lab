# 05 — Arquitetura

## Visão geral

```
 Google Chrome (PC / Poco)
   │  HTTPS + WebSocket (áudio em FLAC, 16 kHz mono)
   ▼
 Caddy (TLS interno) ─── Dell 7567 · Arch/Omarchy · Docker ───────────────
   │
   ▼
 Phoenix LiveView (Elixir) ─── SQLite (Ecto) + VersityGW (S3 local, em storage/: áudio, revisão, backup)
   │  HTTP interno
   ├── judge normalizador, regras fixas e moldes (sem IA)                    [CPU]
   ├── stt   Parakeet TDT → exibição · Parakeet CTC / wav2vec2 CTC → prova   [CPU]
   ├── pron  espeak-ng + wav2vec2 de fonemas → nota por som                  [CPU]
   ├── tts   Kokoro (reserva: Gemini, só com o texto do conteúdo)            [CPU]
   └── llm   Qwen3.5-4B Q4 via Ollama ou llama.cpp (CUDA 12)                 [GPU]

 Syncthing (pasta de entrada) · lembretes no próprio app (WebSocket) · backup
```

Os modelos do diagrama são candidatos; a escolha sai dos testes ([07](07-pontos-em-aberto.md), itens 8 e 20).

**Divisão de responsabilidades** (decisão do usuário, 2026-10-27): o Elixir é o app, com o banco, o tempo real e a interface. O Python cuida da IA e do julgamento das respostas, em serviços chamados por HTTP. Numa rede local de 1 Gb, com um usuário só, a comunicação entre eles não deve pesar.

A GPU de 4 GB fica só para o LLM. Transcrição, voz, pronúncia e julgamento rodam no processador.

## Componentes

| Componente | Escolha | Fallback | Onde roda |
|---|---|---|---|
| Interface e lógica | Phoenix LiveView, com o upload do LiveView para o áudio, um Channel no mesmo WebSocket ([07](07-pontos-em-aberto.md), item 62) | — | Dell |
| Banco | SQLite via `ecto_sqlite3` | — | Dell, em `storage/` |
| Arquivos (S3 local) | VersityGW, que guarda cada objeto como um arquivo comum. O Elixir fala com ele pelo próprio Req, que assina os pedidos ([abaixo](#dados-e-backup)). | — | Dell, em `storage/s3` |
| Julgamento das respostas | Serviço Python com o mesmo código do pipeline de conteúdo: o pacote `fluency.judge`, com o normalizador (`normalize.py`), as regras fixas (`lint.py`) e os moldes (`frames.py`). Uma implementação só, e as medições feitas continuam valendo. A regra do *a/an* depende do CMUdict, que fica commitado em `data/` (licença BSD; 2026-10-27). A camada HTTP é FastAPI (item 61), em `fluency.services.judge`, e lê o pacote do volume `./tmp/packs`, sem escrita e sem enxergar `storage/`. O contrato está em [`data/contracts/judge/v1.json`](../data/contracts/judge/v1.json). | — | Dell (CPU) |
| Serviço de transcrição | Serviço Python (FastAPI) em `fluency.services.speech`, com o núcleo em `fluency.speech`. Recebe o FLAC que o app guarda e devolve, numa chamada só, as duas transcrições com o tempo de cada palavra. Lê o FLAC com o `soundfile`. O contrato está em [`data/contracts/speech/v1.json`](../data/contracts/speech/v1.json) (item 62). | — | Dell (CPU) |
| Transcrição para exibir | Parakeet TDT 0.6B v2 (int8) | faster-whisper small.en (int8) | CPU |
| Transcrição como prova | Parakeet CTC ou wav2vec2 CTC | — | CPU |
| Pronúncia | `facebook/wav2vec2-lv-60-espeak-cv-ft` + espeak-ng. Avaliar o OpenPronounce (MIT) como ponto de partida. | Montreal Forced Aligner | CPU |
| Voz (TTS) | Kokoro-82M via Kokoro-FastAPI, velocidade 0,8 ou 1,0, vozes US e UK | Gemini, se a qualidade do Kokoro não agradar; só recebe o texto do conteúdo (usuário, 2026-11-03) | CPU |
| LLM (Ollama) | Candidatos, decididos pelo conjunto de referência: `qwen3:4b-instruct-2507` q4_K_M (~2,5 GB, só texto) e `qwen3.5:4b` com `think: false` (~3,3 GB; inclui encoder de visão e pode transbordar para a CPU — conferir em `ollama ps`) | `gemma3:4b`; `qwen3.5:2b` como opção rápida | GPU |
| HTTPS na rede local | Certificado próprio (autoassinado), criado quando o app for testado de fato nos aparelhos e instalado no PC e no Poco (decisão do usuário, 2026-10-27), com os nomes do DNS local da rede (Pi-hole). Entra na entrega da voz, porque o PC também usa o app pelo Dell (usuário, 2026-11-03). Sem HTTPS, o navegador não libera o microfone. | Let's Encrypt via DNS-01 | Dell |
| Começo e fim da fala | Um toque começa a gravação e outro termina; depois, você envia ou descarta. O app nunca detecta sozinho o fim da fala ([07](07-pontos-em-aberto.md), item 5). Só o áudio enviado é analisado, e as pausas dentro dele são medidas como fluência. | — | Navegador |
| Ingestão de gravações | Syncthing → pasta de entrada | USB | Dell |
| Lembretes | Agendador no app, SQLite e entrega por WebSocket (LiveView/PubSub) para as abas abertas, sem push ([03](03-requisitos-do-app.md#lembretes)) | `.ics` no calendário do celular (Fase 0) | Dell |

**Modelo CTC como prova é uma hipótese.** A evidência de 2024 mostra vantagem clara só para um CTC treinado com fala de aprendizes; um CTC comum fica perto do Whisper ([04](04-revisao-e-confianca.md)). A escolha final sai do teste de transcrição do conjunto de referência, feito com as suas gravações (`python/fluency/golden_set/score_stt.py`).

## IA local com Ollama (diretrizes a validar)

Vieram da [revisão crítica](09-revisao-critica-2026-10-24.md). Cada uma só é adotada se melhorar as métricas do conjunto de referência.

| Tema | Diretriz |
|---|---|
| Memória | Q4_K_M. Um 4B em Q4 vence um 2B em Q8. O cache de contexto do 4B ocupa ~144 KiB por token: `num_ctx` 4096 ≈ 576 MiB. Acima disso, avaliar `OLLAMA_KV_CACHE_TYPE=q8_0`, que exige flash attention; conferir no log se ele liga na Pascal. |
| Saída | `format` com JSON Schema, schema repetido no prompt, enum fechado para `type` (com `none`), campos na ordem do raciocínio (trecho → tipo → correção) e `num_predict` limitado |
| Amostragem | Correção: temperature 0 e seed fixo. Conversa: 0,7, top_p 0,8, top_k 20. |
| Prompt | Uma tarefa por chamada, instruções curtas, exemplos no formato exato, entrada por último. Prefixo idêntico entre chamadas para reaproveitar o cache; medir `prompt_eval_duration`. |
| Exemplos (few-shot) | 6 a 10, metade corretos (incluindo armadilhas), balanceados, alternando o último rótulo. **Nunca usar itens do conjunto de referência.** |
| Divisão da tarefa | (a) detectar + tipo; (b) corrigir, devolvendo só a frase, com trecho e tipo extraídos por alinhamento (ERRANT); (c) explicação = `rule_id` de uma biblioteca revisada, nunca gerada ao vivo |
| Segunda opinião | Na hora, a correção só vale se dois corretores de famílias diferentes concordarem (ex.: Qwen + GECToR na CPU); senão, fica provisória. No relatório: autoconsistência com k=3. Conferir as licenças antes. |
| Regressão | O mesmo serviço Python do app roda o conjunto. Registrar o digest do modelo, o hash do prompt e do schema, e o seed. Intervalos de confiança e teste pareado (McNemar) ao comparar versões. |
| Fine-tuning | **Não agora.** As ferramentas principais exigem GPUs mais novas (Triton: CC 8.0+; Unsloth: 7.0+) e ainda não há dados rotulados de treino. Um serviço grátis na nuvem com as suas transcrições seria um terceiro novo, e isso é decisão de política sua. |

## Latência estimada

Do momento em que você termina a gravação até o primeiro áudio da resposta, **~1,5 a 3 s**. É uma estimativa: não há benchmark publicado para a 1050 Ti. Não há espera para confirmar o fim da fala, porque é você quem termina a gravação.

| Etapa | Tempo |
|---|---|
| Transcrição | 0,4–1 s |
| LLM até a primeira frase | 0,8–1,5 s |
| Primeira frase falada (Kokoro no processador) | 0,5–1,5 s |

Nos drills não há LLM no caminho. A comparação com as respostas aceitas sai logo depois das duas transcrições do mesmo áudio ([03](03-requisitos-do-app.md#ouvinte-exigente)); o tempo das duas no processador ainda precisa ser medido no Dell.

## Captura de áudio

- O áudio é capturado com AudioWorklet, num AudioContext a 16 kHz: o próprio Chrome converte a taxa do microfone, e o gravador recebe 16 kHz mono, que vira Int16 (usuário, 2026-11-06). Só vira resposta quando você envia; a gravação descartada é apagada na hora ([07](07-pontos-em-aberto.md), item 5).
- O áudio fica no aparelho até o *Send* e sobe uma vez, pelo upload do LiveView. O descartado nunca sai do aparelho ([07](07-pontos-em-aberto.md), item 62).
- **O FLAC é feito no navegador,** com a libflac.js 5.6.0, que é a libFLAC 1.3.4 em WebAssembly, porque nenhum navegador codifica FLAC sozinho. O Mediabunny, a primeira escolha, ficou de fora porque grava o MD5 zerado. O servidor só confere o arquivo: o cabeçalho (16 kHz, mono, 16 bits, número de amostras, até 60 s) e o MD5 do áudio, que o serviço de transcrição confere ao ler ([07](07-pontos-em-aberto.md), item 62; usuário, 2026-11-03).
- O Chrome grava sem supressão de ruído, ganho automático e cancelamento de eco, que podem apagar o *s* de *works*.
- O AudioContext é criado ou retomado num toque na tela, como o Chrome exige para tocar áudio.
- O alvo é o Google Chrome atual, no PC e no Android.
- Para o app não ouvir a própria voz: headset, ou gravar só depois que o áudio do app terminou.

## Dados e backup

- **Os dados privados ficam em `storage/`**, na raiz do projeto e fora do git (decisão do usuário, 2026-10-27): o banco SQLite com o histórico, as gravações do usuário, o áudio gerado, os pacotes da revisão e os arquivos do backup. Não confundir com `data/`, que é o material commitado ([08](08-construcao-do-app.md#estrutura-do-repositório)).
- **Os arquivos** (áudio, pacotes da revisão, backups) ficam no VersityGW, um serviço compatível com S3 que guarda cada objeto como um arquivo comum, em `storage/s3`. O Elixir fala com ele pelo próprio Req, e o Python também fala S3, para os dois terem um padrão só de envio de arquivos. Ele roda no Dell, na rede de casa, por causa das regras 1 e 2 (usuário, 2026-11-06; [07](07-pontos-em-aberto.md), item 62).
  - **`--fsync`:** o VersityGW só confirma o envio com o arquivo no disco, como o banco com o `synchronous` full. Sem a opção, uma queda de energia deixaria a tentativa no banco sem o áudio.
  - **`--nometa`:** a pasta guarda só os FLAC, sem os metadados do S3 em atributos do disco. O hash certo de cada áudio está no banco, e o backup não depende de o disco aceitar esses atributos. O Content-MD5 continua conferido no envio.
  - **No Docker,** o app monta só `./storage/db`, com o banco, e o VersityGW só `./storage/s3`: o app chega ao áudio pelo S3, e o S3 nunca vê o banco.
- Backup automático e sob demanda (decisão do usuário, 2026-10-27): uma rotina agendada no próprio app Elixir (cron) gera o backup todo dia, e um botão gera na hora. Só com o que é nosso; você guarda os arquivos num dispositivo local. Nada vai para a nuvem ([07](07-pontos-em-aberto.md), item 37). A restauração é testada.
- Mudar de máquina ou voltar de uma formatação: o setup do README e a restauração a partir do backup ([07](07-pontos-em-aberto.md), item 2).
- O backup usa formatos abertos (os dados em JSON ou CSV, as gravações como arquivos de áudio), e a restauração lê esses mesmos formatos.
- **As gravações ficam em FLAC,** sem perda, porque são a matéria-prima para transcrever de novo e para a nota de pronúncia. Ocupam perto de 1 MB por minuto de fala (estimativa do Claude). **O backup** compacta a pasta inteira num `.tar.zst` (`tar` com `zstd -19 --long -T0`) ([07](07-pontos-em-aberto.md), itens 7 e 37; 2026-11-03).

## Riscos

| Risco | Mitigação |
|---|---|
| Fim de suporte da Pascal: driver 580, CUDA 12 (o CUDA 13 abandonou a placa), PyTorch 2.14 como última versão compatível | Kernel `linux-lts` no Dell, CUDA 12 dentro dos containers, versões fixadas e Vulkan como saída. No Arch: `nvidia-580xx-dkms`, do AUR. |
| A transcrição "corrige" seus erros | Modelo CTC como prova, comparação de duas transcrições, ouvinte exigente e validação com gravações suas antes |
| A IA local corrige demais | Drills com respostas pré-validadas, correções provisórias e auditoria |
| Disputa pelos 4 núcleos do processador | Fila de tarefas; pronúncia e análises pesadas fora do caminho da resposta |
| Instalar a CA no PC e no Poco | A CA do Caddy é instalada uma vez, com passo a passo documentado |
| Precisão da GPU | Usar int8 ou fp32. Na Pascal, fp16 é muito lento ou vira fp32 sem avisar. |

## Padrões aplicados (do seu perfil)

- Docker para todos os serviços.
- README em toda entrega.
