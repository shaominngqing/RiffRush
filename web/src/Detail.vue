<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  api,
  asset,
  useLoad,
  rememberGame,
  activeGame,
  entryPath,
  favorite,
  favorites,
  addRecent,
  message,
  type Detail,
  type Game,
  type Track,
} from './api'
import { unlockAudio } from './audio'
import EntryRanks from './EntryRanks.vue'
import PosterBackdrop from './PosterBackdrop.vue'
import ListWait from './ListWait.vue'
import { settings } from './client-content'
const route = useRoute(),
  router = useRouter()
const roomOnly = computed(() => route.query.room === '1')
const { data, loading, error, reload } = useLoad(
  () => api<Detail>('/catalog/tracks', 'POST', route.params, route.params.source === 'netease'),
  () => route.path,
)
const { data: portrait } = useLoad(
  async () => {
    const e = data.value?.entry
    return e?.kind === 'artist'
      ? api<{ artwork?: string }>(
          '/catalog/artist-image?' + new URLSearchParams({ id: e.id, storefront: e.storefront }),
        )
      : undefined
  },
  () => data.value?.entry,
)
const playing = ref(''),
  busy = ref(false),
  actionError = ref(''),
  selectedMode = ref<'classic' | 'snippet'>(),
  selectedSeconds = ref<number>()
const mode = computed({
  get: () =>
    selectedMode.value ??
    (route.query.mode === 'classic' || route.query.mode === 'snippet'
      ? route.query.mode
      : settings.value.defaultMode),
  set: (v: 'classic' | 'snippet') => {
    selectedMode.value = v
  },
})
const seconds = computed({
  get: () => {
    const n = Number(route.query.seconds)
    return (
      selectedSeconds.value ?? (Number.isInteger(n) && n >= 1 && n <= 10 ? n : settings.value.clipSeconds)
    )
  },
  set: (v: number) => {
    selectedSeconds.value = v
  },
})
let player: HTMLAudioElement | undefined
const minTracks = computed(() => (data.value?.entry.kind === 'artist' ? 10 : 4))
const playable = computed(() => (data.value?.tracks.length || 0) >= minTracks.value)
const liked = computed(
  () => data.value && favorites.value.some((e) => entryPath(e) === entryPath(data.value!.entry)),
)
function stop() {
  if (player) {
    player.pause()
    player.removeAttribute('src')
    player.load()
    player = undefined
  }
  playing.value = ''
}
async function preview(track: Track) {
  const same = playing.value === track.id
  stop()
  if (same) return
  const sound = (player = new Audio(asset(track.previewUrl)))
  playing.value = track.id
  actionError.value = ''
  sound.onended = stop
  sound.ontimeupdate = () => {
    if (sound.currentTime >= 10) stop()
  }
  try {
    await sound.play()
  } catch {
    if (player === sound) {
      stop()
      actionError.value = '试听播放失败，请重试。'
    }
  }
}
onBeforeUnmount(stop)
watch(
  () => [route.path, route.query.mode, route.query.seconds].join('|'),
  () => {
    stop()
    actionError.value = ''
    selectedMode.value = undefined
    selectedSeconds.value = undefined
  },
)
async function start(room: boolean) {
  if (!data.value || busy.value) return
  stop()
  unlockAudio()
  busy.value = true
  actionError.value = ''
  try {
    const game = await api<Game>(
      '/games',
      'POST',
      {
        selection: data.value.entry,
        room,
        mode: mode.value,
        clipSeconds: seconds.value,
        sharedClips: room, autoSwap: true,
        classicVersion: 3,
        instantFeedback: true,
      },
      true,
    )
    addRecent(data.value.entry)
    rememberGame(game.id)
    await router.push('/game/' + game.id)
  } catch (cause) {
    actionError.value = message(cause)
  } finally {
    busy.value = false
  }
}
</script>
<template>
  <main class="shell page">
    <RouterLink class="back-link" :to="roomOnly ? '/search?room=1' : '/discover'"
      ><RIcon name="next" />{{ roomOnly ? '为房间选专场' : '发现' }}</RouterLink
    >
    <ListWait v-if="loading" class="detail-wait" label="正在读取专场…" />
    <p v-else-if="error" class="state-text error" role="alert">
      {{ error }} <button class="link-button" @click="reload">重试</button>
    </p>
    <ListWait v-else-if="busy" class="detail-wait" music label="正在准备中…" />
    <div v-else-if="data" class="detail-layout">
      <section class="set-settings">
        <header class="set-header entry-hero">
          <PosterBackdrop
            v-if="data.entry.kind === 'artist'"
            variant="result"
            :url="portrait?.artwork || data.entry.artwork"
          />
          <PosterBackdrop v-else variant="tint" :url="data.entry.artwork" />
          <div>
            <small>{{
              data.entry.kind === 'artist'
                ? '歌手专场'
                : data.entry.kind === 'album'
                  ? '专辑专场'
                  : '歌单专场'
            }}</small>
            <h1>{{ data.entry.title }}</h1>
            <p>
              {{
                data.entry.kind === 'artist'
                  ? '每局 ' + Math.min(data.tracks.length, 10) + ' 首'
                  : data.entry.subtitle
              }}
              · {{ data.tracks.length }} 首可玩
            </p>
          </div>
          <Artwork v-if="data.entry.kind !== 'artist'" class="entry-sleeve" :url="data.entry.artwork" />
          <button
            class="icon-button"
            :aria-pressed="liked"
            :aria-label="liked ? '取消收藏' : '收藏专场'"
            @click="favorite(data.entry)"
          >
            <RIcon :name="liked ? 'loved' : 'love'" />
          </button>
        </header>
        <h2>玩法</h2>
        <div class="segmented">
          <button :aria-pressed="mode === 'classic'" @click="mode = 'classic'">经典抢答</button
          ><button :aria-pressed="mode === 'snippet'" @click="mode = 'snippet'">片段猜歌</button>
        </div>
        <p v-if="mode === 'classic'" class="hint">
          每题 10 秒 ·
          {{
            data.entry.kind === 'playlist' && data.tracks.length < 10
              ? '短歌单仅记录本局成绩'
              : '计入本专场榜'
          }}
        </p>
        <div v-else class="range field">
          <label for="clip-seconds">每次听 {{ seconds }} 秒</label
          ><input id="clip-seconds" v-model.number="seconds" type="range" min="1" max="10" /><small
            >可重听、可跳过，答题不限时，仅记录本局成绩。</small
          >
        </div>
        <small v-if="data.notice" class="hint">{{ data.notice }}</small>
        <p v-if="!playable" class="hint">至少需要 {{ minTracks }} 首可玩歌曲才能开始。</p>
        <div class="game-actions">
          <button class="btn primary" :disabled="busy || !playable" @click="start(roomOnly)">
            <RIcon :name="roomOnly ? 'create' : 'play'" />{{ roomOnly ? '创建这个专场的房间' : '开始挑战' }}
          </button>
          <button v-if="!roomOnly" class="btn subtle" :disabled="busy || !playable" @click="start(true)">
            <RIcon name="create" />创建房间
          </button>
        </div>
        <div class="set-links">
          <a
            v-if="data.tracks.some((t) => t.previewUrl.startsWith('asset:assets/melodies/'))"
            href="/assets/melodies/CREDITS.txt"
            target="_blank"
            rel="noopener"
            >音乐署名</a
          >
        </div>
        <p v-if="actionError" class="error" role="alert">
          {{ actionError }}
          <RouterLink v-if="activeGame" :to="'/game/' + activeGame" @click="unlockAudio"
            >继续上一局</RouterLink
          >
        </p>
      </section>
      <section class="tracklist">
        <EntryRanks :entry="data.entry" />
        <header class="section-head">
          <h2>专场曲目</h2>
          <span class="hint">{{ data.tracks.length }} 首可玩</span>
        </header>
        <div v-for="(track, i) in data.tracks" :key="track.id" class="track-row">
          <span class="track-index">{{ String(i + 1).padStart(2, '0') }}</span
          ><Artwork :url="track.artwork" /><span
            ><strong>{{ track.title }}</strong
            ><small>{{ track.artist }}</small></span
          ><button
            class="icon-button"
            :aria-label="(playing === track.id ? '停止试听 ' : '试听 ') + track.title"
            @click="preview(track)"
          >
            <RIcon :name="playing === track.id ? 'pause' : 'play'" :size="17" />
          </button>
        </div>
      </section>
    </div>
  </main>
</template>
