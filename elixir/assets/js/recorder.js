// O gravador do drill (docs/03, "Gravação"; docs/05, "Captura de áudio"; docs/07, itens 5 e 62).
//
//   * Um toque começa a gravação, e outro termina. O app nunca detecta sozinho o fim da fala.
//   * Depois, a pessoa ouve, descarta (Try again) ou envia (Send).
//   * O áudio fica no aparelho até o Send e sobe uma vez, em FLAC, pelo upload do LiveView. O descartado
//     nunca sai daqui: o servidor só fica sabendo do descarte, sem áudio.
//   * 16 kHz, mono e 16 bits. Quem converte a taxa é o próprio Chrome, com um AudioContext a 16 kHz.
//   * O microfone vem sem supressão de ruído, ganho automático e cancelamento de eco, que podem apagar o
//     "s" de "works".
//   * O limite vem do servidor (data-limit-ms), com a contagem regressiva no botão no fim (data-countdown-ms).
//     No limite, a gravação para e espera o envio ou o descarte.
//
// Todos os textos vêm do servidor, no Gettext: o gancho só mostra e esconde os elementos de cada estado
// (data-show) e de cada erro (data-error). O elemento tem phx-update="ignore", e o id sai do item e da última
// tentativa dele: uma reconexão mantém o gancho, com a gravação ainda não enviada, e um id novo, quando o
// drill anda, monta outro gancho do zero. A barra do envio fica fora daqui, desenhada pelo servidor.

import wasmUrl from "../vendor/libflacjs/libflac.min.wasm.wasm"
import {encodeFlac, SAMPLE_RATE} from "./flac"

// Quantas amostras o AudioWorklet junta antes de mandar (128 ms a 16 kHz).
const BATCH = 2048
// Quanto o fim espera o último pedaço do AudioWorklet antes de seguir sem ele (estimativa do agente).
const FLUSH_TIMEOUT_MS = 1000

// Roda na thread de áudio. Junta as amostras e, no pedido de parada, manda o que sobrou e avisa.
const PROCESSOR = `
class FluencyCapture extends AudioWorkletProcessor {
  constructor() {
    super()
    this.buffer = new Float32Array(${BATCH})
    this.size = 0
    this.stopping = false
    this.port.onmessage = () => { this.stopping = true }
  }

  process(inputs) {
    const channel = inputs[0] && inputs[0][0]
    if (channel) {
      for (let i = 0; i < channel.length; i++) {
        this.buffer[this.size++] = channel[i]
        if (this.size === this.buffer.length) this.flush()
      }
    }
    if (this.stopping) {
      this.flush()
      this.port.postMessage("done")
      return false
    }
    return true
  }

  flush() {
    if (this.size > 0) {
      this.port.postMessage(this.buffer.slice(0, this.size))
      this.size = 0
    }
  }
}
registerProcessor("fluency-capture", FluencyCapture)
`

// A libflac.js só carrega no primeiro uso. O .wasm sai do esbuild com hash no nome, e a biblioteca o acha
// pelo FLAC_SCRIPT_LOCATION (libflac_pre.js), lido na hora em que ela carrega.
let flacLibrary = null

function loadFlac() {
  flacLibrary ??= (async () => {
    window.FLAC_SCRIPT_LOCATION = {"libflac.min.wasm.wasm": wasmUrl}
    const Flac = (await import("../vendor/libflacjs/libflac.min.wasm.js")).default
    if (!Flac.isReady()) await new Promise(resolve => { Flac.onready = resolve })
    return Flac
  })()

  // Uma falha não fica guardada: o próximo Send tenta de novo.
  flacLibrary.catch(() => { flacLibrary = null })
  return flacLibrary
}

// O erro do getUserMedia vira uma das mensagens da tela.
function micError(error) {
  switch (error && error.name) {
    case "NotAllowedError":
    case "SecurityError":
      return "denied"
    case "NotFoundError":
    case "OverconstrainedError":
      return "no_device"
    default:
      return "busy"
  }
}

function clock(ms) {
  const seconds = Math.floor(ms / 1000)
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`
}

// Float32 do Web Audio para Int16, o inverso da conversão do navegador (x / 32768).
function toInt16(chunks, total) {
  const samples = new Int16Array(total)
  let at = 0
  for (const chunk of chunks) {
    for (let i = 0; i < chunk.length; i++) {
      samples[at++] = Math.max(-32768, Math.min(32767, Math.round(chunk[i] * 32768)))
    }
  }
  return samples
}

export const Recorder = {
  mounted() {
    this.limit = Math.round((Number(this.el.dataset.limitMs) * SAMPLE_RATE) / 1000)
    this.countdown = Math.round((Number(this.el.dataset.countdownMs) * SAMPLE_RATE) / 1000)
    this.context = null
    this.workletReady = null
    this.forget()

    this.el.addEventListener("click", event => {
      const button = event.target.closest("[data-action]")
      if (!button || button.disabled) return

      switch (button.dataset.action) {
        case "record": return this.record()
        case "stop": return this.stop(false)
        case "listen": return this.listen()
        case "discard": return this.discard()
        case "send": return this.send()
      }
    })

    // O servidor não julgou (o Judge ou a transcrição falharam, ou o arquivo foi recusado): a gravação
    // continua aqui, e o Send tenta de novo.
    this.handleEvent("recorder:failed", () => {
      if (this.state === "sending") this.show("review")
    })

    this.show("idle")
  },

  // Uma reconexão perde o upload que estava no caminho: volta para o Send.
  reconnected() {
    if (this.state === "sending") this.show("review")
  },

  destroyed() {
    this.releaseMic()
    this.stopPlayback()
    this.forget()
    if (this.context) this.context.close().catch(() => {})
    this.context = null
  },

  // --- Estados -------------------------------------------------------------------------------------------

  show(state, error = null) {
    this.state = state
    for (const el of this.el.querySelectorAll("[data-show]")) {
      el.hidden = !el.dataset.show.split(" ").includes(state)
    }
    for (const el of this.el.querySelectorAll("[data-error]")) {
      el.hidden = el.dataset.error !== error
    }
    for (const el of this.el.querySelectorAll("[data-action]")) {
      el.disabled = state === "starting" || state === "sending"
    }
  },

  fail(error) {
    this.releaseMic()
    this.forget()
    this.show("idle", error)
  },

  forget() {
    this.chunks = []
    this.total = 0
    this.atLimit = false
  },

  // --- Gravar --------------------------------------------------------------------------------------------

  record() {
    if (this.state !== "idle") return

    if (!window.isSecureContext || !navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      return this.fail("insecure")
    }
    if (!window.AudioContext || !window.AudioWorkletNode) return this.fail("unsupported")

    // O AudioContext nasce ou volta dentro do toque, como o Chrome exige (docs/05).
    try {
      this.context ??= new AudioContext({sampleRate: SAMPLE_RATE, latencyHint: "interactive"})
    } catch (_error) {
      return this.fail("unsupported")
    }
    if (this.context.sampleRate !== SAMPLE_RATE) return this.fail("unsupported")

    const resumed = this.context.resume()
    this.forget()
    this.show("starting")
    // A biblioteca do FLAC carrega enquanto a pessoa fala, para o Send não esperar por ela.
    loadFlac().catch(() => {})
    this.open(resumed)
  },

  async open(resumed) {
    let stream
    try {
      await resumed
      // O gancho saiu da tela enquanto o Chrome retomava o áudio.
      if (!this.context) return
      this.workletReady ??= this.context.audioWorklet.addModule(
        URL.createObjectURL(new Blob([PROCESSOR], {type: "text/javascript"})),
      )
      await this.workletReady
    } catch (_error) {
      this.workletReady = null
      return this.fail("unsupported")
    }

    try {
      stream = await navigator.mediaDevices.getUserMedia({
        audio: {
          channelCount: 1,
          echoCancellation: false,
          noiseSuppression: false,
          autoGainControl: false,
        },
      })
    } catch (error) {
      return this.fail(micError(error))
    }

    // A tela mudou enquanto o Chrome abria o microfone.
    if (this.state !== "starting" || !this.context) {
      stream.getTracks().forEach(track => track.stop())
      return
    }

    this.stream = stream
    try {
      // O Chrome converte o microfone para a taxa do AudioContext, 16 kHz, ao ligar a fonte.
      this.source = this.context.createMediaStreamSource(stream)
      // Uma entrada mono, explícita: um microfone estéreo vira a média dos dois canais.
      this.node = new AudioWorkletNode(this.context, "fluency-capture", {
        numberOfInputs: 1,
        numberOfOutputs: 1,
        outputChannelCount: [1],
        channelCount: 1,
        channelCountMode: "explicit",
        channelInterpretation: "speakers",
      })
      this.node.port.onmessage = ({data}) => this.receive(data)
      this.source.connect(this.node)
      // A saída é silêncio; ligar ao destino só garante que o Chrome processe o nó.
      this.node.connect(this.context.destination)
    } catch (_error) {
      return this.fail("unsupported")
    }

    this.tick()
    this.show("recording")
  },

  receive(data) {
    if (data === "done") {
      if (this.flushed) this.flushed()
      return
    }
    if (this.state !== "recording" && this.state !== "stopping") return

    const take = Math.min(this.limit - this.total, data.length)
    if (take > 0) {
      this.chunks.push(take === data.length ? data : data.subarray(0, take))
      this.total += take
    }
    if (this.state === "recording") {
      this.tick()
      if (this.total >= this.limit) this.stop(true)
    }
  },

  // O tempo e, no fim, a contagem regressiva no botão. Contam as amostras, não o relógio.
  tick() {
    const left = this.limit - this.total
    const counting = left <= this.countdown
    this.text("[data-elapsed]", clock((this.total * 1000) / SAMPLE_RATE))
    this.text("[data-countdown]", String(Math.ceil(left / SAMPLE_RATE)))
    this.toggle("[data-countdown]", counting)
    this.toggle("[data-stop-icon]", !counting)
  },

  async stop(atLimit) {
    if (this.state !== "recording") return
    this.state = "stopping"
    this.atLimit = atLimit

    // O AudioWorklet manda o que ainda tem antes de parar: o fim da fala não se perde.
    await new Promise(resolve => {
      const timer = setTimeout(resolve, FLUSH_TIMEOUT_MS)
      this.flushed = () => {
        clearTimeout(timer)
        resolve()
      }
      this.node.port.postMessage("stop")
    })
    this.flushed = null
    this.releaseMic()

    if (this.total === 0) return this.fail("empty")
    // Só zeros é o que entrega um microfone no mudo do sistema: não vale ouvir nem enviar (docs/08).
    if (this.chunks.every(chunk => chunk.every(sample => sample === 0))) return this.fail("silent")

    const template = this.el.querySelector("[data-recorded]").dataset.template
    this.text("[data-recorded]", template.replace("%{time}", clock((this.total * 1000) / SAMPLE_RATE)))
    this.show("review")
    this.toggle("[data-limit-note]", this.atLimit)
  },

  releaseMic() {
    if (this.node) {
      this.node.port.onmessage = null
      this.node.disconnect()
    }
    if (this.source) this.source.disconnect()
    if (this.stream) this.stream.getTracks().forEach(track => track.stop())
    this.node = this.source = this.stream = null
  },

  // --- Depois de gravar ----------------------------------------------------------------------------------

  // Ouvir a própria gravação, no aparelho. Outro toque para.
  listen() {
    if (this.state !== "review") return
    if (this.player) return this.stopPlayback()

    const buffer = this.context.createBuffer(1, this.total, SAMPLE_RATE)
    const channel = buffer.getChannelData(0)
    let at = 0
    for (const chunk of this.chunks) {
      channel.set(chunk, at)
      at += chunk.length
    }

    this.context.resume()
    const player = this.context.createBufferSource()
    player.buffer = buffer
    player.connect(this.context.destination)
    player.onended = () => {
      if (this.player === player) this.stopPlayback()
    }
    player.start()
    this.player = player
    this.el.querySelector("[data-action=listen]").setAttribute("aria-pressed", "true")
  },

  stopPlayback() {
    const player = this.player
    this.player = null
    if (player) {
      player.onended = null
      try { player.stop() } catch (_error) { /* já tinha acabado */ }
      player.disconnect()
    }
    const button = this.el.querySelector("[data-action=listen]")
    if (button) button.setAttribute("aria-pressed", "false")
  },

  // Try again: a gravação some daqui na hora, e o servidor só conta o descarte.
  discard() {
    if (this.state !== "review") return
    this.stopPlayback()
    this.forget()
    this.show("idle")
    this.pushEvent("discard", {})
  },

  async send() {
    if (this.state !== "review") return
    this.stopPlayback()
    this.show("sending")

    let file
    try {
      const flac = encodeFlac(await loadFlac(), toInt16(this.chunks, this.total))
      file = new File([flac], "answer.flac", {type: "audio/flac"})
    } catch (_error) {
      this.show("review", "encode")
      return
    }

    // O resto é do servidor: ou o drill anda e este elemento é trocado, ou chega "recorder:failed".
    this.upload("audio", [file])
  },

  // --- Ajudantes -----------------------------------------------------------------------------------------

  text(selector, value) {
    const el = this.el.querySelector(selector)
    if (el) el.textContent = value
  },

  toggle(selector, visible) {
    const el = this.el.querySelector(selector)
    if (el) el.hidden = !visible
  },
}
