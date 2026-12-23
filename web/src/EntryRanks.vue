<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { api, useLoad, type Entry, type Game, type Rank } from './api'
import EntryRankRows from './EntryRankRows.vue'
import RankDetails from './RankDetails.vue'
const props = withDefaults(
  defineProps<{
    entry: Entry
    version?: number
    runId?: string
    standing?: Game['standing']
    ready?: boolean
  }>(),
  { version: 3, ready: true },
)
const route = useRoute(),
  router = useRouter()
const scope = computed(() =>
  [props.entry.source, props.entry.storefront, props.entry.kind, props.entry.id].join(':'),
)
const full = computed(() => route.query.standings === 'entry'),
  offset = ref(0),
  locate = ref(false)
const list = ref<HTMLElement>(),
  selected = ref<Rank>()
type Board = { entries: Rank[]; mine: Rank | null; total: number }
function request(offset: number, limit: number) {
  return api<Board>(
    '/leaderboard?' +
      new URLSearchParams({
        period: 'all',
        classicVersion: String(props.version),
        scope: scope.value,
        offset: String(offset),
        limit: String(limit),
      }),
    'GET',
    undefined,
    true,
  )
}
const compact = useLoad(
  () => (props.ready ? request(0, 3) : Promise.resolve(undefined)),
  () => [scope.value, props.version, props.ready],
)
const expanded = useLoad(
  () => (full.value && props.ready ? request(offset.value, 50) : Promise.resolve(undefined)),
  () => [scope.value, props.version, props.ready, full.value, offset.value],
)
const mini = computed(() => compact.data.value)
const board = computed(() => expanded.data.value)
const rows = computed(() => {
  const b = mini.value
  if (!b) return []
  return b.mine && !b.entries.some((r) => r.uid === b.mine!.uid) ? [...b.entries, b.mine] : b.entries
})
const movement = computed(() => {
  const s = props.standing
  return s?.personalBest &&
    mini.value?.mine?.gameId === props.runId &&
    s.previousRank &&
    s.rank === mini.value?.mine?.rank &&
    s.previousRank > s.rank
    ? '上升 ' + (s.previousRank - s.rank) + ' 名'
    : undefined
})
function open() {
  offset.value = 0
  router.push({ query: { ...route.query, standings: 'entry' }, state: { entryBoardOpened: true } })
}
function close() {
  if (history.state.entryBoardOpened) router.back()
  else {
    const { standings, ...query } = route.query
    router.replace({ query })
  }
}
function focusMine() {
  const element = list.value?.querySelector<HTMLElement>(
    '[data-entry-rank="' + board.value?.mine?.rank + '"]',
  )
  element?.focus({ preventScroll: true })
  element?.scrollIntoView({
    block: 'center',
    behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth',
  })
}
function locateMine() {
  if (!board.value?.mine) return
  const start = Math.floor((board.value.mine.rank - 1) / 50) * 50
  if (start === offset.value) focusMine()
  else {
    locate.value = true
    offset.value = start
  }
}
watch(board, async (b) => {
  if (!b) return
  await nextTick()
  if (locate.value) {
    locate.value = false
    focusMine()
  } else list.value?.closest('dialog')?.scrollTo(0, 0)
})
watch(full, (open) => {
  if (!open) {
    selected.value = undefined
    locate.value = false
    offset.value = 0
  }
})
</script>
<template>
  <section class="result-table entry-ranks">
    <header class="section-head">
      <h2><RIcon name="trophy" :size="19" /> {{ entry.title }}挑战榜</h2>
      <button class="text-link" @click="open">完整榜单 <RIcon name="next" :size="13" /></button>
    </header>
    <p v-if="compact.error.value" class="hint">
      {{ compact.error.value }} <button class="link-button" @click="compact.reload">重试</button>
    </p>
    <p v-else-if="!mini" class="hint wait-inline" role="status">
      <WaitMark :size="22" />{{ ready ? '正在读取榜单…' : '正在记录战绩…' }}
    </p>
    <p v-else-if="!rows.length" class="hint">本专场暂无经典抢答纪录。</p>
    <template v-else
      ><EntryRankRows :rows="rows" :mine="mini.mine" :movement="movement" @select="selected = $event" />
      <p v-if="!mini.mine" class="hint">你还未上榜</p></template
    >
  </section>
  <RModal v-if="full" class="entry-full" :title="entry.title + '挑战榜'" @close="close">
    <div ref="list">
      <div class="entry-board-id">
        <Artwork :url="entry.artwork" /><span
          >{{ entry.kind === 'artist' ? '歌手' : entry.kind === 'album' ? '专辑' : '歌单' }}专场 ·
          经典抢答</span
        >
      </div>
      <p v-if="expanded.error.value" class="hint">
        {{ expanded.error.value }} <button class="link-button" @click="expanded.reload">重试</button>
      </p>
      <p v-else-if="!board" class="hint wait-inline" role="status"><WaitMark :size="22" />正在读取榜单…</p>
      <template v-else
        ><div class="entry-position">
          <div>
            <small>我的专场最佳</small
            ><strong>{{
              board.mine
                ? board.mine.score.toLocaleString('en-US', {
                    minimumFractionDigits: 1,
                    maximumFractionDigits: 1,
                  })
                : '暂未上榜'
            }}</strong
            ><small v-if="board.mine">第 {{ board.mine.rank }} 名 / {{ board.total }} 人</small>
          </div>
          <button v-if="board.mine" class="btn subtle" @click="locateMine">定位到我</button>
        </div>
        <p class="entry-period">
          全部时间 <span>{{ board.total }} 位玩家</span>
        </p>
        <EntryRankRows
          v-if="board.entries.length"
          :rows="board.entries"
          :mine="board.mine"
          @select="selected = $event"
        />
        <p v-else>榜首虚位以待</p>
        <div v-if="board.total > 50" class="entry-paging">
          <button :disabled="offset === 0" @click="offset -= 50">上一页</button>{{ offset / 50 + 1 }} /
          {{ Math.ceil(board.total / 50)
          }}<button :disabled="offset + 50 >= board.total" @click="offset += 50">下一页</button>
        </div>
      </template>
    </div>
  </RModal>
  <RankDetails
    v-if="selected"
    :player="selected"
    :title="entry.title + '挑战榜'"
    @close="selected = undefined"
  />
</template>
