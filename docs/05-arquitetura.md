# 05 — Arquitetura (proposta inicial)

## Visão geral

```
 Navegador (PC / Poco / iPad)
   │  HTTPS + WebSocket (áudio PCM 16 kHz mono)
   ▼
 Caddy (TLS interno) ─── Dell 7567 · Arch/Omarchy · Docker ───────────────
   │
   ▼
 Phoenix LiveView (Elixir) ─── SQLite (Ecto) + /data (áudio, imports, exports)
   │  HTTP interno
   ├── stt   Parakeet TDT → exibição · Parakeet CTC / wav2vec2 CTC → prova   [CPU]
   ├── pron  espeak-ng + wav2vec2 de fonemas → nota por som                  [CPU]
   ├── tts   Kokoro (fallback: Piper)                                        [CPU]
   └── llm   Qwen3.5-4B Q4 via Ollama ou llama.cpp (CUDA 12)                 [GPU]

 Syncthing (pasta de entrada) · ntfy (lembretes) · backup
```

A GPU de 4 GB fica só para o LLM. Transcrição, voz e pronúncia rodam no processador.

## Componentes

| Componente | Escolha | Fallback | Onde roda |
|---|---|---|---|
| Interface e lógica | Phoenix LiveView, com Phoenix Channels para o áudio | — | Dell |
| Banco | SQLite via `ecto_sqlite3` | — | Dell, em `/data` |
| Transcrição para exibir | Parakeet TDT 0.6B v2 (int8) | faster-whisper small.en (int8) | CPU |
| Transcrição como prova | Parakeet CTC ou wav2vec2 CTC | — | CPU |
| Pronúncia | `facebook/wav2vec2-lv-60-espeak-cv-ft` + espeak-ng. Avaliar o OpenPronounce (MIT) como ponto de partida. | Montreal Forced Aligner | CPU |
| Voz (TTS) | Kokoro-82M via Kokoro-FastAPI, velocidade 0,8 ou 1,0, vozes US e UK | Piper | CPU |
| LLM | Qwen3.5-4B Q4, sem modo de raciocínio, contexto de 8k | Llama 3.2 3B, Phi-4-mini, Gemma | GPU |
| HTTPS na rede local | Caddy `tls internal` ou mkcert, com a CA instalada no Poco e no iPad | Let's Encrypt via DNS-01 | Dell |
| Fim da fala | Push-to-talk no início; depois Silero VAD com tolerância maior a pausas | — | — |
| Ingestão de gravações | Syncthing → pasta de entrada | USB | Dell |
| Lembretes | ntfy no próprio Dell + app Android | — | Dell |

**Por que o modelo CTC como prova:** ele mantém mais os erros de quem está aprendendo do que o Whisper. Detalhes em [04](04-revisao-e-confianca.md).

## Latência estimada

Do fim da sua fala até o primeiro áudio da resposta, **~2 a 3,5 s**. É uma estimativa: não há benchmark publicado para a 1050 Ti.

| Etapa | Tempo |
|---|---|
| Espera para confirmar o fim da fala | 0,5–0,7 s |
| Transcrição | 0,4–1 s |
| LLM até a primeira frase | 0,8–1,5 s |
| Primeira frase falada (Kokoro no processador) | 0,5–1,5 s |

Nos drills não há LLM no caminho. A comparação com as respostas aceitas sai logo depois da transcrição.

## Captura de áudio

- O áudio é capturado com AudioWorklet, que lê a taxa de amostragem real do aparelho. Depois é convertido para 16 kHz mono Int16 e enviado por WebSocket seguro.
- O AudioContext é criado ou retomado num toque na tela, como o iOS exige.
- O JavaScript é compilado para rodar no Safari 15.
- Para o app não ouvir a própria voz: headset ou push-to-talk.

## Dados e backup

- Tudo fica em `/data`: SQLite, áudio, importações e exportações.
- Backup automático (o destino está em aberto) e restauração testada.
- Mudar de máquina é copiar `/data` e rodar `docker compose up`.
- Exportação e importação em formato aberto (JSON ou CSV).

## Riscos

| Risco | Mitigação |
|---|---|
| Fim de suporte da Pascal: driver 580, CUDA 12 (o CUDA 13 abandonou a placa), PyTorch 2.14 como última versão compatível | Kernel `linux-lts` no Dell, CUDA 12 dentro dos containers, versões fixadas e Vulkan como saída. No Arch: `nvidia-580xx-dkms`, do AUR. |
| A transcrição "corrige" seus erros | Modelo CTC como prova, comparação de duas transcrições, ouvinte exigente e validação com gravações suas antes |
| A IA local corrige demais | Drills com respostas pré-validadas, correções provisórias e auditoria |
| Bugs de gravação no Safari 15 (iPad) | AudioWorklet em vez de MediaRecorder; o iPad fica focado em escuta |
| Disputa pelos 4 núcleos do processador | Fila de tarefas; pronúncia e análises pesadas fora do caminho da resposta |
| Instalar certificados nos celulares | A CA do Caddy é instalada uma vez, com passo a passo documentado |
| Precisão da GPU | Usar int8 ou fp32. Na Pascal, fp16 é muito lento ou vira fp32 sem avisar. |

## Padrões aplicados (do seu perfil)

- Docker para todos os serviços.
- README em toda entrega.
