// O FLAC da gravação, feito no navegador pela libFLAC (libflac.js), 16 kHz, mono e 16 bits (docs/05, "Captura
// de áudio"). Sem rede e sem DOM: recebe a biblioteca já carregada, para a mesma função rodar no navegador e
// na prova fora dele.
//
// O número de amostras e o MD5 precisam estar no STREAMINFO: o servidor e o serviço de transcrição recusam o
// FLAC sem o número, e o serviço confere o MD5 (data/contracts/speech/v1.json). A libFLAC escreve o STREAMINFO
// no começo, antes de ver o áudio, e sem poder voltar no arquivo só entrega o final, com o MD5, no callback de
// metadados. Aqui ele volta para o cabeçalho, como o exemplo da libflac.js faz (example/util/data-util.js).

export const SAMPLE_RATE = 16000

const BITS = 16
// O nível padrão do programa flac: o tamanho quase não muda acima dele, e o tempo cresce.
const COMPRESSION = 5
// Quantas amostras vão por chamada, para a memória da libFLAC não crescer com a gravação.
const STEP = 16384

// O STREAMINFO é o primeiro bloco: "fLaC", o cabeçalho do bloco (4 bytes) e 34 bytes de dados.
const FRAME_SIZES_AT = 12
const MD5_AT = 26
const STREAMINFO_END = 42

// Codifica `samples` (Int16Array, mono) e devolve o arquivo (Uint8Array). Lança um Error em qualquer falha:
// um FLAC sem o número de amostras ou sem o MD5 nunca sai daqui.
export function encodeFlac(Flac, samples, sampleRate = SAMPLE_RATE) {
  if (samples.length === 0) throw new Error("flac: no samples")

  // Com o número de amostras conhecido, a libFLAC já o escreve no STREAMINFO. A verificação decodifica cada
  // quadro e compara com a entrada: um FLAC que não volta igual não sai daqui.
  const encoder = Flac.create_libflac_encoder(sampleRate, 1, BITS, COMPRESSION, samples.length, true, 0)
  if (!encoder) throw new Error("flac: could not create the encoder")

  const chunks = []
  let info = null

  try {
    const status = Flac.init_encoder_stream(
      encoder,
      data => { chunks.push(data) },
      metadata => { if (metadata) info = metadata },
    )
    if (status !== 0) throw new Error(`flac: init status ${status}`)

    // A libFLAC lê inteiros de 32 bits, com o valor de 16.
    for (let start = 0; start < samples.length; start += STEP) {
      const block = Int32Array.from(samples.subarray(start, start + STEP))
      if (!Flac.FLAC__stream_encoder_process_interleaved(encoder, block, block.length)) {
        throw new Error(`flac: encoder state ${Flac.FLAC__stream_encoder_get_state(encoder)}`)
      }
    }

    if (!Flac.FLAC__stream_encoder_finish(encoder)) {
      throw new Error(`flac: finish state ${Flac.FLAC__stream_encoder_get_state(encoder)}`)
    }
  } finally {
    Flac.FLAC__stream_encoder_delete(encoder)
  }

  const flac = concat(chunks)
  completeStreamInfo(flac, info, samples.length, sampleRate)
  return flac
}

// Põe no STREAMINFO o que a libFLAC só sabe no fim (o MD5 e os tamanhos de quadro) e confere o resto.
function completeStreamInfo(flac, info, total, sampleRate) {
  if (!info) throw new Error("flac: no final STREAMINFO")
  if (flac.length < STREAMINFO_END) throw new Error("flac: too short")

  const view = new DataView(flac.buffer, flac.byteOffset, flac.byteLength)
  const magic = String.fromCharCode(flac[0], flac[1], flac[2], flac[3])
  // O primeiro bloco: tipo 0 (STREAMINFO), com 34 bytes. O bit mais alto diz se é o último.
  if (magic !== "fLaC" || (flac[4] & 0x7f) !== 0 || view.getUint32(4) % 0x1000000 !== 34) {
    throw new Error("flac: no STREAMINFO at the start")
  }

  // 20 bits de taxa, 3 de canais menos 1, 5 de bits menos 1 e 36 de amostras.
  const rate = (flac[18] << 12) | (flac[19] << 4) | (flac[20] >> 4)
  const channels = ((flac[20] >> 1) & 0x7) + 1
  const bits = (((flac[20] & 0x1) << 4) | (flac[21] >> 4)) + 1
  const samples = (flac[21] & 0x0f) * 2 ** 32 + view.getUint32(22)

  if (rate !== sampleRate || channels !== 1 || bits !== BITS) throw new Error("flac: wrong format")
  if (samples !== total || info.total_samples !== total) throw new Error("flac: wrong sample count")

  const md5 = hexBytes(info.md5sum)
  if (md5.length !== 16 || md5.every(byte => byte === 0)) throw new Error("flac: no MD5")

  putUint24(flac, FRAME_SIZES_AT, info.min_framesize)
  putUint24(flac, FRAME_SIZES_AT + 3, info.max_framesize)
  flac.set(md5, MD5_AT)
}

function putUint24(bytes, at, value) {
  bytes[at] = (value >> 16) & 0xff
  bytes[at + 1] = (value >> 8) & 0xff
  bytes[at + 2] = value & 0xff
}

function hexBytes(hex) {
  if (typeof hex !== "string" || !/^[0-9a-f]{32}$/i.test(hex)) return []
  return Array.from({length: 16}, (_, i) => parseInt(hex.slice(i * 2, i * 2 + 2), 16))
}

function concat(chunks) {
  const out = new Uint8Array(chunks.reduce((size, chunk) => size + chunk.length, 0))
  let at = 0
  for (const chunk of chunks) {
    out.set(chunk, at)
    at += chunk.length
  }
  return out
}
