import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { activeGame, api, apiBase, ApiError, message, rememberGame, session, type Game, type Track } from './api'
import { audioEngine, PreviewDownloadError, loadClip, playCue, unlockAudio, type Clip } from './audio'
import type { RoundResult } from '../../server/src/store-types'

type Review = { track: Track; hit: boolean; elapsed: number }
export type ReviewedRound = RoundResult & { artist?: string; artwork?: string }
type Tap = { url: string; index: number; choice: number; elapsedMs: number }
export function useMatch(id: string) {
  const game = shallowRef<Game>(),
    uid = ref(''),
    now = ref(Date.now())
  const me = computed(() => game.value?.players.find((p) => p.uid === uid.value))
  const clips: Clip[] = [],
    buffered = ref(0),
    progress = ref(0)
  const error = ref(''),
    audioError = ref(''),
    needsAudio = ref(false),
    busy = ref(false)
  const tap = shallowRef<Tap>(),
    lastCue = ref(-1)
  const reviewKey = 'riffrush.review.' + id
  const observed = ref<Record<number, Review>>(JSON.parse(sessionStorage.getItem(reviewKey) || '{}'))
  const review = computed<ReviewedRound[]>(() => {
    const rounds = game.value?.rounds
    if (rounds?.length)
      return rounds.map((round, i) => ({ ...round, artist: observed.value[i]?.track.artist, artwork: observed.value[i]?.track.artwork }))
    return Object.values(observed.value).map(({ track, hit, elapsed }) => ({
      title: track.title, artist: track.artist, artwork: track.artwork, elapsed, outcome: hit ? 'hit' : 'miss',
    }))
  })
  const stopped = new AbortController()
  let socket: WebSocket | undefined,
    poll = 0,
    clock = 0,
    offset = 0
  let fetching: { index: number; controller: AbortController } | undefined
  const preparing = ref(false)
  let refreshing: Promise<boolean> | undefined
  let playing = -1,
    retryTap = false
  let sound: AudioBufferSourceNode | undefined,
    startTime = 0
  const endpoint = '/games/' + encodeURIComponent(id)
  function stopAudio() {
    if (sound) {
      sound.onended = null
      sound.stop()
      sound.disconnect()
      sound = undefined
    }
  }
  function play(index: number, elapsed: number) {
    stopAudio()
    const ctx = audioEngine(),
      clip = clips[index]
    if (!clip || document.hidden || ctx.state !== 'running') return
    playing = index
    if (elapsed >= clip.audio.duration) return
    sound = ctx.createBufferSource()
    sound.buffer = clip.audio
    sound.connect(ctx.destination)
    sound.start(0, elapsed)
    startTime = ctx.currentTime - elapsed
    sound.onended = () => {
      sound?.disconnect()
      sound = undefined
      progress.value = 1
    }
  }
  function feedback(hit: boolean, streak: number, perfect: boolean) {
    if (lastCue.value === game.value?.index || document.hidden) return
    lastCue.value = game.value!.index
    playCue(!hit ? 'miss' : perfect ? 'perfect' : streak >= 2 ? 'combo' : 'hit')
  }
  function apply(next: Game) {
    if (stopped.signal.aborted) return
    const old = game.value
    if (
      old &&
      ((next.audioRevision ?? 0) < (old.audioRevision ?? 0) || next.serverNow < old.serverNow ||
        (next.index < old.index && next.phase !== 'finished') ||
        (next.index === old.index && old.phase === 'reveal' && next.phase === 'playing'))
    )
      return
    let changed = -1
    if (old && next.audioRevision !== old.audioRevision) {
      changed = old.audio.findIndex((a, i) => a.url !== next.audio[i]?.url)
      if (changed >= 0) {
        if (fetching && changed <= fetching.index) fetching.controller.abort()
        clips.length = Math.min(clips.length, changed)
        buffered.value = clips.length
      }
      audioError.value = ''
    }
    if (next.index !== old?.index || changed === next.index) {
      stopAudio()
      tap.value = undefined
      playing = -1
      progress.value = 0
      retryTap = false
    }
    game.value = next
    error.value = ''
    // A room can finish buffering in the lobby. Starting it opens a new
    // loading phase that still needs an acknowledgement from each player.
    if (
      ((next.phase === 'loading' && old?.phase !== 'loading') ||
        (changed >= 0 && ['loading', 'lobby'].includes(next.phase))) &&
      clips.length >= Math.min(3, next.audio.length) &&
      clips.length > next.index
    ) {
      void action('loaded', { index: next.index, buffered: clips.length, audioRevision: next.audioRevision }).catch((e) => {
        audioError.value = message(e)
      })
    }
    const player = me.value
    if (!player) {
      stopAudio()
      if (activeGame.value === id) rememberGame(null)
      error.value = '你已退出这个房间。'
      window.clearInterval(poll)
      return
    }
    const answerKey = next.question?.correct ?? next.question?.answerKey
    if (player.answered && answerKey != null && next.phase !== 'finished')
      feedback(player.choice === answerKey, player.streak || 0, !!player.award?.perfect)
    if (next.phase === 'reveal' || next.phase === 'finished') {
      stopAudio()
      const q = next.question
      if (q?.track && !observed.value[next.index]) {
        const hit = player.choice === q.correct
        observed.value[next.index] = { track: q.track, hit, elapsed: player.award?.elapsed ?? 10000 }
        sessionStorage.setItem(reviewKey, JSON.stringify(observed.value))
      }
    }
    if (next.phase === 'finished' || next.phase === 'aborted') {
      if (activeGame.value === id) rememberGame(null)
      stopAudio()
      if (next.phase === 'aborted' || next.persisted) window.clearInterval(poll)
    } else {
      rememberGame(id)
    }
  }
  async function action(name: string, body?: unknown) {
    const next = await api<Game>(endpoint + '/' + name, 'POST', body, true)
    apply(next)
  }
  function refresh() {
    return refreshing ??= fetchSnapshot().finally(() => { refreshing = undefined })
  }
  async function fetchSnapshot() {
    try {
      const start = Date.now()
      const next = await api<Game>(endpoint, 'GET', undefined, true)
      const auth = await session()
      if (stopped.signal.aborted) return false
      uid.value = auth.sub
      offset = next.serverNow - Math.round((Date.now() + start) / 2)
      apply(next)
      if (next.phase !== 'aborted' && !(next.phase === 'finished' && next.persisted) &&
          (!socket || socket.readyState === WebSocket.CLOSED)) {
        const url = new URL(apiBase + '/live', location.href)
        url.protocol = url.protocol === 'https:' ? 'wss:' : 'ws:'
        const connection = (socket = new WebSocket(url))
        connection.onopen = () => connection.send(JSON.stringify({ token: auth.access_token, gameId: id }))
        connection.onmessage = (event) => apply(JSON.parse(event.data))
      }
      if (!document.hidden && (clips.length < next.audio.length || audioError.value)) void prepare()
      return true
    } catch (e) {
      error.value = message(e)
      if (e instanceof ApiError && [400, 403, 404].includes(e.status)) {
        if (activeGame.value === id) rememberGame(null)
        clearInterval(poll)
      }
      return false
    }
  }
  async function prepare() {
    const g = game.value
    if (!g || preparing.value || ['aborted', 'finished'].includes(g.phase) || stopped.signal.aborted) return
    if (audioEngine().state !== 'running') {
      needsAudio.value = true
      return
    }
    needsAudio.value = false
    preparing.value = true
    audioError.value = ''
    const acknowledge = () => action('loaded', { index: game.value!.index, buffered: clips.length, audioRevision: game.value!.audioRevision })
    try {
      if (clips.length >= Math.min(3, g.audio.length) && clips[g.index]) await acknowledge()
      while (!stopped.signal.aborted) {
        const current = game.value!
        const i = Math.max(clips.length, current.index)
        if (i >= current.audio.length || ['finished', 'aborted'].includes(current.phase)) break
        const url = current.audio[i].url
        const claim = current.sharedClips
          ? async (startMs: number) =>
              (await api<{ startMs: number }>(endpoint + '/clips/' + i, 'PUT', { startMs, url }, true)).startMs
          : undefined
        const controller = new AbortController()
        fetching = { index: i, controller }
        let clip: Clip
        try {
          clip = await loadClip(url, current.clipSeconds, controller.signal, !!current.code && !current.sharedClips, claim)
        } catch (e) {
          if (stopped.signal.aborted || document.hidden) break
          if (game.value!.audioRevision !== current.audioRevision) continue
          if (!(e instanceof PreviewDownloadError) || current.audioRevision == null) throw e
          audioError.value = '试听暂不可用，正在自动换歌…'
          await action('replace-audio', { index: i, url })
          if (game.value!.audioRevision === current.audioRevision) break
          continue
        } finally {
          fetching = undefined
        }
        if (stopped.signal.aborted) break
        if (game.value!.audioRevision !== current.audioRevision) continue
        clips[i] = clip
        buffered.value = clips.length
        audioError.value = ''
        if (clips.length >= Math.min(3, current.audio.length)) await acknowledge()
      }
    } catch (e) {
      if (!stopped.signal.aborted) audioError.value = message(e) + '，正在自动重试…'
    } finally {
      preparing.value = false
    }
  }
  async function enableAudio() {
    unlockAudio()
    try {
      await audioEngine().resume()
      needsAudio.value = false
      await prepare()
    } catch {
      audioError.value = '无法开启声音，请再次点按。'
    }
  }
  function tick() {
    now.value = Date.now() + offset
    const g = game.value,
      player = me.value
    if (
      !g ||
      g.phase !== 'playing' ||
      !player ||
      tap.value ||
      player.answered ||
      document.hidden ||
      now.value < g.startsAt
    )
      return
    const elapsed = (now.value - g.startsAt) / 1000
    if (g.mode === 'classic' && elapsed >= 10) {
      stopAudio()
      feedback(false, 0, false)
      return
    }
    if (playing !== g.index && clips[g.index]) {
      if (audioEngine().state === 'running') play(g.index, g.mode === 'snippet' ? 0 : elapsed)
      else needsAudio.value = true
    }
    if (sound) progress.value = Math.min(1, (audioEngine().currentTime - startTime) / g.clipSeconds)
  }
  async function submit(answer: Tap, retryImmediately = false): Promise<void> {
    retryTap = false
    try {
      await action('answer', answer)
    } catch (e) {
      if (stopped.signal.aborted || tap.value !== answer) return
      const synced = await refresh()
      if (!stopped.signal.aborted && tap.value === answer && game.value?.phase === 'playing' && me.value && !me.value.answered) {
        if (retryImmediately && synced) return submit(answer)
        retryTap = true
        error.value = message(e)
      }
    }
  }
  const enabled = computed(() => {
    const g = game.value
    return (
      !!g &&
      g.phase === 'playing' &&
      now.value >= g.startsAt &&
      !document.hidden &&
      buffered.value > g.index &&
      !needsAudio.value &&
      !tap.value &&
      !me.value?.answered &&
      (g.mode === 'snippet' || now.value < g.deadline)
    )
  })
  function answer(choice: number) {
    const g = game.value,
      player = me.value
    if (!g || !player || !enabled.value) return
    const elapsedMs = Math.max(0, Date.now() + offset - g.startsAt)
    if (g.mode === 'classic' && elapsedMs >= 10000) return
    const value = { url: g.audio[g.index].url, index: g.index, choice, elapsedMs }
    tap.value = value
    stopAudio()
    void submit(value, true)
  }
  function visibility() {
    stopAudio()
    playing = -1
    if (!document.hidden) {
      if (audioEngine().state !== 'running') void audioEngine().resume().catch(() => {})
      void refresh()
    }
  }
  function audioStateChanged() {
    needsAudio.value = audioEngine().state !== 'running'
    if (!needsAudio.value && !document.hidden && game.value && clips.length < game.value.audio.length) void prepare()
  }
  async function command(name: string, body?: unknown) {
    if (busy.value) return
    busy.value = true
    try {
      await action(name, body)
    } catch (e) {
      error.value = message(e)
    } finally {
      busy.value = false
    }
  }
  onMounted(() => {
    clock = window.setInterval(tick, 60)
    poll = window.setInterval(() => {
      if (retryTap && tap.value && game.value?.phase === 'playing' && !me.value?.answered) void submit(tap.value)
      else void refresh()
    }, 3000)
    document.addEventListener('visibilitychange', visibility)
    audioEngine().addEventListener('statechange', audioStateChanged)
    void refresh()
  })
  onBeforeUnmount(() => {
    stopped.abort()
    fetching?.controller.abort()
    clearInterval(clock)
    clearInterval(poll)
    stopAudio()
    socket?.close()
    document.removeEventListener('visibilitychange', visibility)
    audioEngine().removeEventListener('statechange', audioStateChanged)
  })
  return {
    game,
    me,
    uid,
    now,
    buffered,
    preparing,
    progress,
    clips,
    error,
    audioError,
    needsAudio,
    busy,
    tap,
    review,
    enabled,
    answer,
    prepare,
    enableAudio,
    command,
    refresh,
    replay() {
      if (game.value && enabled.value && game.value.mode === 'snippet') play(game.value.index, 0)
    },
    leave: () => action('leave'),
  }
}
