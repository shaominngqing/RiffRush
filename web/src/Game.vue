<script setup lang="ts">
import { computed, onMounted, onBeforeUnmount, ref, watch } from 'vue'
import { onBeforeRouteLeave, onBeforeRouteUpdate, useRoute, useRouter } from 'vue-router'
import { useMatch } from './match'
import MatchResult from './MatchResult.vue'
import PosterBackdrop from './PosterBackdrop.vue'
import ListWait from './ListWait.vue'
import { api, rememberGame } from './api'
const route = useRoute(),
  router = useRouter()
const {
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
  enableAudio,
  command,
  replay,
  leave,
  refresh,
} = useMatch(String(route.params.id))
const lobbyAudioReady = computed(() => buffered.value >= Math.min(3, game.value?.audio.length ?? 3) && me.value?.loaded && !needsAudio.value)
const dialog = ref(''),
  copied = ref(''),
  leaveBusy = ref(false),
  allowLeave = ref(false)
let resolveLeave: ((value: boolean) => void) | undefined
function confirmNavigation() {
  if (allowLeave.value || !game.value || ['finished', 'aborted'].includes(game.value.phase)) return true
  resolveLeave?.(false)
  dialog.value = 'leave'
  return new Promise<boolean>((resolve) => {
    resolveLeave = resolve
  })
}
onBeforeRouteLeave(confirmNavigation)
onBeforeRouteUpdate((to, from) => to.params.id === from.params.id || confirmNavigation())
function cancelLeave() {
  dialog.value = ''
  resolveLeave?.(false)
  resolveLeave = undefined
}
async function confirmLeave() {
  leaveBusy.value = true
  try {
    await leave()
    rememberGame(null)
    allowLeave.value = true
    dialog.value = ''
    if (resolveLeave) {
      resolveLeave(true)
      resolveLeave = undefined
    } else await router.push('/')
  } catch {
    cancelLeave()
    error.value = '退出未送达，请检查网络后重试。'
  } finally {
    leaveBusy.value = false
  }
}
const score = computed(() => me.value?.score ?? 0)
const displayScore = ref(0)
let frame = 0,
  toastTimer = 0
watch(score, (to) => {
  cancelAnimationFrame(frame)
  const from = displayScore.value,
    start = performance.now()
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) {
    displayScore.value = to
    return
  }
  function count(time: number) {
    const t = Math.min(1, (time - start) / 430)
    displayScore.value = from + (to - from) * (1 - Math.pow(1 - t, 3))
    if (t < 1) frame = requestAnimationFrame(count)
  }
  frame = requestAnimationFrame(count)
})
const choice = computed(() => me.value?.answered ? me.value.choice : tap.value?.choice)
const correct = computed(
  () =>
    game.value?.question?.correct ??
    (me.value?.answered ? game.value?.question?.answerKey : undefined),
)
const revealed = computed(() => correct.value != null)
const remaining = computed(() => Math.min(10, Math.max(0, ((game.value?.deadline || 0) - now.value) / 1000)))
const countdown = computed(() => Math.max(0, Math.ceil(((game.value?.startsAt || 0) - now.value) / 1000)))
const inRound = computed(() => game.value?.phase === 'playing' || game.value?.phase === 'reveal')
const portrait = ref<string>()
watch(
  () => game.value?.entry.id,
  async (_, __, cleanup) => {
    portrait.value = undefined
    const entry = game.value?.entry
    if (entry?.kind !== 'artist' || entry.artwork) return
    let current = true
    cleanup(() => {
      current = false
    })
    const query = new URLSearchParams({ id: entry.id, storefront: entry.storefront })
    const photo = await api<{ artwork?: string }>('/catalog/artist-image?' + query).catch(() => undefined)
    if (current) portrait.value = photo?.artwork
  },
  { immediate: true },
)
const poster = computed(() => {
  const question = game.value?.question
  const index = choice.value != null && choice.value >= 0 ? choice.value : correct.value
  if (!question || index == null) return
  const track = revealed.value && index === correct.value ? question.track : undefined
  return {
    title: question.options[index],
    artist: question.optionArtists?.[index] || track?.artist,
    artwork: question.optionArtwork?.[index] || track?.artwork,
  }
})
const subtitle = computed(() => {
  if (poster.value)
    return poster.value.artist || (choice.value === -1 ? '已跳过' : choice.value == null ? '超时未答' : '你选的歌')
  if (countdown.value) return '准备听歌'
  if (choice.value === -1) return '已跳过'
  return game.value?.mode === 'snippet' ? game.value.clipSeconds + ' 秒片段 · 不限时，可重播' : '正在播放哪首歌？'
})
const verdict = computed(() => {
  if (!revealed.value) return { icon: 'lock', label: '等待揭晓' }
  if (choice.value === correct.value) return { icon: 'ready', label: '答对了' }
  if (choice.value == null) return { icon: 'wait', label: '超时未答 · 0 分' }
  if (choice.value === -1) return { icon: 'wait', label: '已跳过' }
  return { icon: 'miss', label: '答错了' }
})
const signal = computed(() => {
  const g = game.value
  const peaks = g && buffered.value > g.index ? clips[g.index]?.peaks : undefined
  if (!g || !peaks?.length || revealed.value || choice.value != null || countdown.value)
    return [6, 12, 9, 18, 11, 15, 7]
  const index = Math.floor(progress.value * g.clipSeconds * 20)
  return Array.from({ length: 7 }, (_, i) => 3 + 15 * Math.sqrt(peaks[(index + i * 2) % peaks.length]))
})
const origin = ref<{ x: number; y: number; index: number }>()
const flight = computed(() => {
  const award = me.value?.award
  if (!origin.value || origin.value.index !== game.value?.index || !award?.base) return
  return {
    ...origin.value,
    gain: award.base + award.combo + award.perfect,
    streak: award.combo ? me.value?.streak ?? 0 : 0,
    combo: award.combo,
    perfect: award.perfect > 0,
  }
})
const outcomes = { hit: '答对', miss: '答错', timeout: '超时', skip: '跳过' }
function choose(index: number, event?: MouseEvent) {
  if (!enabled.value || !game.value) return
  const el = document.querySelector<HTMLElement>('[data-answer="' + index + '"]')
  const r = el?.getBoundingClientRect()
  if (r) origin.value = {
    index: game.value.index,
    x: event?.clientX || r.left + r.width / 2,
    y: event?.clientY || r.top + r.height / 2,
  }
  answer(index)
}
function keyboard(e: KeyboardEvent) {
  if (dialog.value || e.repeat || e.ctrlKey || e.metaKey || e.altKey || !enabled.value) return
  if (/^[1-4]$/.test(e.key)) {
    e.preventDefault()
    choose(Number(e.key) - 1)
  }
}
onMounted(() => window.addEventListener('keydown', keyboard))
onBeforeUnmount(() => {
  cancelAnimationFrame(frame)
  clearTimeout(toastTimer)
  window.removeEventListener('keydown', keyboard)
})
async function share(text: string) {
  try {
    if (navigator.share) await navigator.share({ text })
    else {
      await navigator.clipboard.writeText(text)
      copied.value = '已复制'
      clearTimeout(toastTimer)
      toastTimer = window.setTimeout(() => (copied.value = ''), 2200)
    }
  } catch (cause) {
    if (!(cause instanceof DOMException && cause.name === 'AbortError')) {
      copied.value = text
      dialog.value = 'copy'
    }
  }
}
</script>
<template>
  <main class="shell game-page">
    <header v-if="!inRound" class="game-bar">
      <RouterLink class="back-link" to="/"><RIcon name="next" />返回</RouterLink
      ><span class="brand small-brand"><img src="/assets/brand/mark.svg" alt="" />RiffRush</span>
    </header>
    <p v-if="error" class="error" role="alert">
      {{ error }} <button v-if="!game" class="link-button" @click="refresh">重试</button>
    </p>
    <p v-if="!game && !error" class="state-text" role="status"><WaitMark />正在连接对局…</p>
    <template v-if="game && me">
      <div
        v-if="!['finished', 'aborted'].includes(game.phase) && (needsAudio || audioError)"
        class="notice"
        role="status"
      >
        <span>{{ audioError || '点按开启本局声音' }}</span
        ><button v-if="needsAudio" class="btn subtle" @click="enableAudio">
          开启声音
        </button>
      </div>
      <section v-if="game.phase === 'lobby'" class="lobby">
        <header class="room-pass">
          <p>好友对战 · 房间码</p>
          <h1>{{ game.code }}</h1>
          <button class="btn light" @click="share('来 RiffRush 一起猜歌，房间码 ' + game.code)">
            <RIcon name="share" />邀请朋友
          </button>
        </header>
        <header class="section-head">
          <h2>{{ game.entry.title }}</h2>
          <small>{{ game.players.length }}/5 人</small>
        </header>
        <div v-for="p in game.players" :key="p.uid" class="track-row">
          <img class="avatar" :src="'/assets/avatars/' + p.avatar + '.webp'" alt="" /><span
            ><strong>{{ p.nickname }}</strong
            ><small>{{ p.uid === game.host ? '房主' : '玩家' }}</small></span
          ><small>{{ p.ready ? '已准备' : '等待准备' }}</small>
        </div>
        <ListWait v-if="preparing && !lobbyAudioReady" music label="正在准备中…" />
        <div class="game-actions">
          <button class="btn subtle" :disabled="busy || (!me.ready && !lobbyAudioReady)" @click="command('ready', { ready: !me.ready })">
            {{ me.ready ? '取消准备' : '我准备好了' }}</button
          ><button
            v-if="game.host === uid"
            class="btn primary"
            :disabled="busy || !lobbyAudioReady || game.players.length < 2 || !game.players.every((p) => p.ready)"
            @click="command('start')"
          >
            开始对战
          </button>
        </div>
      </section>
      <section v-else-if="game.phase === 'loading'" class="loading-stage">
        <h1>{{ game.entry.title }}</h1>
        <ListWait v-if="!needsAudio && !audioError" music label="正在准备中…" />
      </section>
      <div v-else-if="game.phase === 'aborted'" class="empty">
        <h1>本局已结束</h1>
        <p>{{ game.message }}</p>
        <RouterLink class="btn primary" to="/">返回开玩</RouterLink>
      </div>
      <section v-else-if="game.phase === 'finished'" class="result">
        <MatchResult
          :game="game"
          :player="me"
          :review="review"
          :portrait="portrait || game.entry.artwork"
          @review="dialog = 'review'"
          @share="share('我在 RiffRush 的「' + game.entry.title + '」拿到了 ' + score.toFixed(1) + ' 分！')"
          @retry-save="command('save')"
        />
      </section>
      <section v-else-if="game.question" class="match">
        <header class="match-title">
          <strong class="question-index">{{ game.index + 1 }}</strong
          ><span>/ {{ game.audio.length }} 首</span>
          <span :key="score" class="score-number">{{ displayScore.toFixed(1) }}<small> 分</small></span>
          <RouterLink class="round-close" to="/" aria-label="离开本局"
            ><RIcon name="close" :size="17"
          /></RouterLink>
        </header>
        <div class="round-progress">
          <i
            v-for="i in game.audio.length"
            :key="i"
            :class="{ done: i - 1 < game.index, current: i - 1 === game.index }"
          ></i>
        </div>
        <div class="stage-layout">
          <section class="quiz-banner">
            <Transition name="poster-swap">
              <div :key="poster ? 'song:' + poster.title : 'entry'" class="quiz-poster" :class="poster ? 'song' : game.entry.kind">
                <PosterBackdrop v-if="poster" variant="song" :url="poster.artwork" />
                <PosterBackdrop v-else-if="game.entry.kind === 'artist'" variant="artist" :url="portrait || game.entry.artwork" />
                <PosterBackdrop v-else :variant="game.entry.kind === 'album' ? 'album' : 'playlist'" :url="game.entry.artwork" />
                <Artwork v-if="!poster && game.entry.kind === 'album' && game.entry.artwork" class="entry-cover" fallback="album" :url="game.entry.artwork" />
                <div class="banner-copy">
                  <span v-if="poster" class="poster-verdict" :class="{ wrong: verdict.icon === 'miss' }" role="img" :aria-label="verdict.label">
                    <RIcon :name="verdict.icon" :size="12" />
                  </span>
                  <div v-else class="audio-signal" aria-hidden="true">
                    <i v-for="(h, i) in signal" :key="i" :style="{ height: h + 'px' }"></i>
                  </div>
                  <h1>{{ poster?.title ?? game.entry.title }}</h1>
                  <p>{{ subtitle }}</p>
                </div>
                <button v-if="!poster && game.mode === 'snippet' && !countdown && choice == null && !revealed"
                  class="round-dial" :disabled="!enabled" @click="replay" aria-label="重听片段" title="重听片段">
                  <RIcon name="replay" />
                </button>
                <div v-else-if="!poster" class="round-dial" role="img"
                  :aria-label="choice != null ? '等待揭晓' : countdown ? '准备听歌' : '还剩 ' + Math.ceil(remaining) + ' 秒'">
                  <svg viewBox="0 0 50 50" aria-hidden="true">
                    <circle cx="25" cy="25" r="23" />
                    <circle cx="25" cy="25" r="23" pathLength="100" :stroke-dasharray="(countdown || choice != null ? 100 : remaining * 10) + ' 100'" />
                  </svg>
                  <RIcon v-if="choice != null || countdown" :name="choice != null ? 'lock' : 'wait'" />
                  <strong v-else>{{ Math.ceil(remaining) }}</strong>
                </div>
              </div>
            </Transition>
          </section>
          <div class="answers">
            <header class="answer-head">
              <h2>选出歌名</h2>
              <small>按 1–4 作答</small>
            </header>
            <button
              v-for="(option, i) in game.question.options"
              :key="i"
              class="answer"
              :class="{
                hit: correct === i,
                solution: correct === i && choice !== i,
                miss: correct != null && choice === i && correct !== i,
                locked: choice === i,
              }"
              :disabled="!enabled"
              :data-answer="i"
              @click="choose(i, $event)"
            >
              <Artwork
                class="option-cover"
                fallback="album"
                :url="game.question.optionArtwork?.[i]"
                :key="game.index + '-' + i"
              />
              <span class="option-title" :key="game.index">{{ option }}</span>
              <small v-if="choice === i || correct === i" class="option-status">
                <RIcon :name="correct == null ? 'lock' : correct === i ? 'ready' : 'miss'" :size="15" />
                {{
                  correct == null ? '已锁定' : choice !== i ? '正确答案' : correct === i ? '答对了' : '答错了'
                }}
              </small>
            </button>
            <div v-if="game.mode === 'snippet'" class="round-hint">
              <button class="link-button" :disabled="!enabled" @click="choose(-1)">跳过这首</button>
            </div>
          </div>
        </div>
        <div v-if="game.index === 0 && countdown" class="countdown">
          <b :key="countdown">{{ countdown }}</b>
        </div>
        <span
          v-if="flight"
          :key="game.index"
          class="score-flight"
          aria-hidden="true"
          :style="{ left: flight.x + 'px', top: flight.y + 'px' }"
          >+{{ flight.gain.toFixed(1)
          }}<small v-if="flight.combo">{{ flight.streak }} 连击 +{{ flight.combo }}</small
          ><small v-if="flight.perfect">十题全对 +200</small></span
        >
      </section>
    </template>
    <p v-if="copied === '已复制'" class="toast" role="status">{{ copied }}</p>
  </main>
  <RModal v-if="dialog === 'leave'" title="离开这局？" @close="cancelLeave"
    ><p>{{ game?.code ? '游戏开始后离开，会结束这个房间的对局。' : '本局进度将结束。' }}</p>
    <div class="game-actions">
      <button class="btn subtle" @click="cancelLeave">继续猜</button
      ><button class="btn primary" :disabled="leaveBusy" @click="confirmLeave">离开</button>
    </div></RModal
  >
  <RModal v-if="dialog === 'review'" title="本局回顾" @close="dialog = ''"
    ><div v-for="(item, i) in review" :key="i" class="review-row">
      <span
        >{{ item.title }}<small v-if="item.artist">{{ item.artist }}</small></span
      ><small>{{ outcomes[item.outcome] }} · {{ (item.elapsed / 1000).toFixed(2) }} 秒</small>
    </div></RModal
  >
  <RModal v-if="dialog === 'copy'" title="复制分享内容" @close="dialog = ''"
    ><p>{{ copied }}</p></RModal
  >
</template>
