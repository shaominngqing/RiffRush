import { asset } from './api'

export type Cue = 'hit' | 'miss' | 'combo' | 'perfect'
let engine: AudioContext | undefined
const cues = new Map<Cue, AudioBuffer>()
export function audioEngine() {
  return (engine ??= new AudioContext())
}
export function unlockAudio() {
  const ctx = audioEngine()
  void ctx.resume().catch(() => {})
  for (const name of ['hit', 'miss', 'combo', 'perfect'] as const) {
    if (!cues.has(name))
      fetch('/assets/sounds/' + name + '.wav')
        .then((r) => r.arrayBuffer())
        .then((b) => ctx.decodeAudioData(b))
        .then((b) => cues.set(name, b))
        .catch(() => {})
  }
}
export function playCue(name: Cue) {
  const buffer = cues.get(name)
  if (!buffer || !engine || engine.state !== 'running') return
  const sound = engine.createBufferSource()
  sound.buffer = buffer
  sound.connect(engine.destination)
  sound.start()
}
export class PreviewDownloadError extends Error {}
export type Clip = { audio: AudioBuffer; peaks: number[] }
export async function loadClip(
  url: string,
  seconds: number,
  signal: AbortSignal,
  legacyRoom: boolean,
  claim?: (ms: number) => Promise<number>,
): Promise<Clip> {
  const ctx = audioEngine()
  const download = async () => {
    signal.throwIfAborted()
    const controller = new AbortController()
    const abort = () => controller.abort()
    const timeout = window.setTimeout(abort, 40000)
    signal.addEventListener('abort', abort, { once: true })
    try {
      const response = await fetch(asset(url), { signal: controller.signal })
      if (!response.ok) throw new Error('试听下载失败')
      return await response.arrayBuffer()
    } finally {
      clearTimeout(timeout)
      signal.removeEventListener('abort', abort)
    }
  }
  const readPreview = async () => {
    const decoded = await ctx.decodeAudioData(await download())
    signal.throwIfAborted()
    const step = Math.round(decoded.sampleRate / 20),
      width = legacyRoom ? 200 : seconds * 20
    const peaks = new Array<number>(Math.floor(decoded.length / step)).fill(0)
    if (peaks.length < width) throw new Error('试听长度不足，请换一个专场')
    for (let c = 0; c < decoded.numberOfChannels; c++) {
      const samples = decoded.getChannelData(c)
      for (let i = 0; i < peaks.length; i++) {
        let peak = peaks[i]
        for (let n = i * step; n < (i + 1) * step; n++) peak = Math.max(peak, Math.abs(samples[n]))
        peaks[i] = peak
      }
    }
    // Same 20 Hz envelope, clear-onset test and 95% audible-window cutoff as Flutter.
    const level = Math.max(0.008, Math.max(...peaks) * 0.06)
    const voiced = [0]
    for (const p of peaks) voiced.push(voiced.at(-1)! + Number(p >= level))
    const windows: { start: number; count: number; clear: boolean }[] = []
    for (let start = 0; start + width <= peaks.length; start++) {
      const count = voiced[start + width] - voiced[start]
      if (count >= 5)
        windows.push({ start, count, clear: peaks[start] >= level && voiced[start + 6] - voiced[start] >= 5 })
    }
    let ms = 0
    if (legacyRoom) {
      // Older Flutter rooms all choose the first clear ten-second window.
      if (Math.max(...peaks) < 0.003) throw new Error('这段试听几乎没有声音')
      let best = -1
      for (const w of windows) {
        if (voiced[w.start + 6] - voiced[w.start] < 5 || w.count <= best) continue
        best = w.count
        ms = w.start * 50
        if (width - best <= 4) break
      }
    } else {
      if (!windows.length) throw new Error('这段试听几乎没有声音')
      const clear = windows.some((w) => w.clear) ? windows.filter((w) => w.clear) : windows
      const best = Math.max(...clear.map((w) => w.count))
      const pool = clear.filter((w) => w.count >= best - Math.floor(best / 20))
      ms = pool[Math.floor(Math.random() * pool.length)].start * 50
    }
    return { decoded, peaks, ms }
  }
  const preview = await readPreview().catch(async () => {
    signal.throwIfAborted()
    await new Promise(resolve => setTimeout(resolve, 1000))
    return readPreview().catch(() => {
      signal.throwIfAborted()
      throw new PreviewDownloadError('试听不可用')
    })
  })
  const { decoded, peaks } = preview
  let ms = preview.ms
  if (claim) ms = await claim(ms)
  signal.throwIfAborted()
  const offset = Math.round((ms * decoded.sampleRate) / 1000)
  const audio = ctx.createBuffer(
    decoded.numberOfChannels,
    Math.min(decoded.length - offset, seconds * decoded.sampleRate),
    decoded.sampleRate,
  )
  for (let c = 0; c < audio.numberOfChannels; c++)
    audio.copyToChannel(decoded.getChannelData(c).subarray(offset, offset + audio.length), c)
  return { audio, peaks: peaks.slice(Math.round(ms / 50), Math.round(ms / 50) + seconds * 20) }
}
