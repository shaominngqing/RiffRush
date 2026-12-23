<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { api, useLoad, profile, message, type Rank } from './api'
import { useRoute, useRouter } from 'vue-router'
import RankDetails from './RankDetails.vue'
const props = defineProps<{
  scope: string
  specific: boolean
  period: string
  periodLabel: string
  title: string
  rule: string
}>()
const emit = defineEmits<{ pick: []; widen: []; entry: [scope: string, title: string] }>()
type Board = { entries: Rank[]; total: number; mine: Rank | null }
const pageSize = 24,
  start = ref(0),
  extra = ref<Rank[]>([]),
  pageError = ref(''),
  busy = ref(false),
  lastSelected = ref<Rank>()
const route = useRoute(), router = useRouter()
const list = ref<HTMLElement>(),
  locating = ref(false),
  highlight = ref<number>()
function fetchPage(offset: number) {
  return api<Board>(
    '/leaderboard?' +
      new URLSearchParams({
        scope: props.scope,
        period: props.period,
        classicVersion: '3',
        limit: String(pageSize),
        offset: String(offset),
      }),
    'GET',
    undefined,
    true,
  )
}
const { data, error, reload } = useLoad(
  () => fetchPage(start.value),
  () => start.value,
)
const rows = computed(() => [...(data.value?.entries || []), ...extra.value])
const mine = computed(() => data.value?.mine)
const score = (n: number) => n.toLocaleString('en-US', { minimumFractionDigits: 1, maximumFractionDigits: 1 })
function move(offset: number, locate = false) {
  locating.value = locate
  extra.value = []
  pageError.value = ''
  start.value = offset
}
async function more() {
  if (busy.value) return
  const at = start.value
  busy.value = true
  pageError.value = ''
  try {
    const page = await fetchPage(at + rows.value.length)
    if (at !== start.value) return
    const seen = new Set(rows.value.map((row) => row.uid))
    if (!page.entries.length || page.entries.some((row) => seen.has(row.uid))) {
      move(0)
      if (at === 0) reload()
      return
    }
    extra.value.push(...page.entries)
  } catch (e) {
    if (at === start.value) pageError.value = message(e)
  } finally {
    busy.value = false
  }
}
function focusMine() {
  const row = list.value?.querySelector<HTMLButtonElement>('[data-mine="true"]')
  if (!row) return
  row.focus({ preventScroll: true })
  row.scrollIntoView({
    block: 'center',
    behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth',
  })
  highlight.value = mine.value?.rank
}
function locate() {
  if (!mine.value) return
  if (rows.value.some((r) => r.uid === mine.value?.uid)) {
    focusMine()
    return
  }
  move(Math.floor((mine.value.rank - 1) / pageSize) * pageSize, true)
}
watch(data, async (board) => {
  if (board && locating.value) {
    locating.value = false
    await nextTick()
    focusMine()
  }
})
const selected = computed(() => {
  const uid = route.query.player
  return uid ? [lastSelected.value, mine.value, ...rows.value].find(row => row?.uid === uid) : undefined
})
function inspect(row: Rank) {
  lastSelected.value = row
  router.push({ query: { ...route.query, player: row.uid }, state: { fromBoard: true } })
}
function closeDetails() {
  if (history.state.fromBoard) router.back()
  else router.replace({ query: { ...route.query, player: undefined } })
}
function openSet() {
  const r = selected.value
  if (!r?.setTitle) return
  emit('entry', r.scope, r.setTitle)
}
</script>
<template>
  <section class="region" :aria-label="title">
    <div v-if="error" class="feedback" role="status">
      {{ error }} <button class="btn subtle" @click="reload">重试</button>
    </div>
    <div v-else-if="!data" class="feedback wait-inline" role="status">
      <WaitMark :size="26" />正在读取榜单…
    </div>
    <div v-else class="result-grid">
      <aside class="sidebar">
        <div class="me">
          <div class="me-head">
            <img
              class="avatar"
              :src="'/assets/avatars/' + (mine?.avatar ?? profile.avatar) + '.webp'"
              alt=""
            />我的排名
          </div>
          <template v-if="mine"
            ><div class="position">
              <span
                >第 <b class="digit">{{ mine.rank }}</b> 名</span
              >
              <div>
                <strong class="digit">{{ score(mine.score) }}</strong
                ><small>本榜个人最佳</small>
              </div>
            </div>
            <div class="me-foot">
              <span>{{ mine.setTitle }}</span
              ><button @click="locate">定位到我 <RIcon name="down" :size="12" /></button></div
          ></template>
          <template v-else
            ><strong class="no-rank">暂未上榜</strong><small>你在当前范围内还没有成绩。</small></template
          >
        </div>
        <div class="scope-rule">
          <b>收录范围</b>
          <p>{{ rule }}</p>
        </div>
      </aside>
      <section ref="list" class="records">
        <header>
          <h2>{{ title }}</h2>
          <small>{{ periodLabel }} · {{ data.total }} 人</small>
        </header>
        <div v-if="!rows.length" class="empty">
          <RIcon name="trophy" :size="27" /><strong>这个范围还没有成绩</strong
          ><button class="btn subtle" @click="period === 'all' ? emit('pick') : emit('widen')">
            {{ period === 'all' ? '选择其他专场' : '查看全部时间' }}
          </button>
        </div>
        <template v-else
          ><button v-if="start > 0" class="page-link" @click="move(Math.max(0, start - pageSize))">
            上一页
          </button>
          <div class="lines" :class="{ specific }">
            <div class="line labels">
              <span>名次</span><span>玩家</span><span v-if="!specific" class="set">得分专场</span
              ><span>最佳成绩</span>
            </div>
            <button
              v-for="(r, i) in rows"
              :key="r.uid + '-' + r.rank"
              class="line player-line"
              :class="{ own: r.uid === mine?.uid, first: r.rank === 1, found: r.rank === highlight }"
              :style="{ '--delay': Math.min(i, 5) * 24 + 'ms' }"
              :data-mine="r.uid === mine?.uid"
              @animationend="r.rank === highlight && (highlight = undefined)"
              @click="inspect(r)"
            >
              <b class="digit rank">{{ String(r.rank).padStart(2, '0') }}</b
              ><span class="who"
                ><img class="avatar" :src="'/assets/avatars/' + r.avatar + '.webp'" alt="" /><span
                  ><strong>{{ r.nickname }}{{ r.uid === mine?.uid ? ' · 你' : '' }}</strong
                  ><small v-if="!specific">{{ r.setTitle }}</small></span
                ></span
              ><span v-if="!specific" class="set">{{ r.setTitle }}</span
              ><b class="digit pts">{{ score(r.score) }}</b>
            </button>
          </div>
          <p v-if="pageError" role="status">{{ pageError }}</p>
          <button v-if="start + rows.length < data.total" class="page-link" :disabled="busy" @click="more">
            {{ busy ? '正在读取…' : pageError ? '重试' : '查看更多名次' }}
            <RIcon name="down" :size="12" /></button
        ></template>
      </section>
    </div>
    <RankDetails
      v-if="selected"
      :player="selected"
      :title="title + ' · ' + periodLabel"
      @close="closeDetails"
      ><button
        v-if="!specific && selected.setTitle && selected.scope.split(':').length === 4"
        class="btn primary entry-jump"
        @click="openSet"
      >
        查看{{ selected.setTitle }}挑战榜
      </button></RankDetails
    >
  </section>
</template>
<style scoped>
.region {
  padding: 26px 0 20px;
  min-height: 340px;
}
.result-grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(225px, 29%);
  gap: 27px;
  align-items: start;
}
.sidebar {
  grid-row: 1;
  grid-column: 2;
  position: sticky;
  top: 18px;
}
.records {
  grid-row: 1;
  grid-column: 1;
  min-width: 0;
}
.me {
  position: relative;
  overflow: hidden;
  padding: 16px;
  background: linear-gradient(130deg, #352531, #29212c);
  border: 1px solid #65503c;
  border-radius: 17px;
}
.me-head,
.position,
.me-foot,
.records header,
.who {
  display: flex;
  align-items: center;
  gap: 8px;
}
.me-head {
  font-size: 13px;
  font-weight: 700;
}
.me-head img {
  width: 28px;
  height: 28px;
}
.position,
.me-foot,
.records header {
  justify-content: space-between;
}
.position {
  margin: 16px 0 12px;
}
.digit {
  font:
    italic 900 27px/1 'Barlow Score',
    sans-serif;
}
.position span b {
  font-size: 41px;
  color: var(--gold);
}
.position div {
  text-align: right;
}
.position div strong,
.position div small,
.no-rank {
  display: block;
}
.position small,
.me > small,
.me-foot,
.records header small,
.set,
.who small,
.scope-rule {
  font-size: 12px;
  color: var(--muted);
}
.me-foot {
  border-top: 1px solid #ffffff1a;
  padding-top: 5px;
}
.me-foot span,
.set,
.who strong,
.who small {
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.me-foot button {
  min-height: 34px;
  white-space: nowrap;
  color: var(--gold);
  display: flex;
  align-items: center;
  gap: 5px;
}
.scope-rule {
  margin: 16px 5px;
}
.scope-rule b {
  color: var(--paper);
}
.scope-rule p {
  margin-top: 5px;
}
.no-rank {
  margin-top: 10px;
  font-size: 20px;
}
.records header {
  margin: 0 0 10px;
}
.records h2 {
  font-size: 21px;
  margin: 0;
}
.records header small {
  flex: none;
}
.records header small:before {
  content: '';
  display: inline-block;
  width: 5px;
  height: 5px;
  background: var(--mint);
  border-radius: 50%;
  margin-right: 6px;
  vertical-align: middle;
}
.lines {
  border: 1px solid var(--edge);
  border-radius: 15px;
  overflow: hidden;
  background: #1e1825;
}
.line {
  display: grid;
  grid-template-columns: 34px minmax(0, 1fr) minmax(70px, 25%) auto;
  align-items: center;
  gap: 9px;
  width: 100%;
  padding: 0 13px;
  text-align: left;
}
.specific .line {
  grid-template-columns: 34px minmax(0, 1fr) auto;
}
.labels {
  font-size: 11px;
  min-height: 28px;
  color: var(--muted);
  background: #261f2d;
}
.labels > :last-child,
.pts {
  text-align: right;
}
.player-line {
  border-top: 1px solid #ffffff13;
  min-height: 56px;
  border-radius: 0;
}
.player-line:hover,
.player-line:focus-visible {
  background: #302737;
  outline-offset: -2px;
}
.who,
.who > span {
  min-width: 0;
}
.who .avatar {
  width: 31px;
  height: 31px;
}
.who strong {
  display: block;
  font-size: 14px;
}
.who small {
  display: none;
}
.first .rank,
.own .rank,
.own .pts {
  color: var(--gold);
}
.own {
  box-shadow: inset 3px 0 var(--gold);
  background: #362a34;
}
.page-link,
.feedback {
  min-height: 46px;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  width: 100%;
}
.entry-jump {
  margin-top: 16px;
}
.empty {
  min-height: 180px;
}
.feedback {
  height: 200px;
  color: var(--muted);
}
@keyframes record-in {
  from {
    opacity: 0;
    transform: translate3d(0, 8px, 0);
  }
}
@keyframes sweep {
  from {
    transform: translateX(-120%);
  }
  to {
    transform: translateX(120%);
  }
}
@keyframes located {
  from {
    background: #71543b;
  }
  to {
    background: #362a34;
  }
}
@media (prefers-reduced-motion: no-preference) {
  .result-grid {
    animation: record-in 230ms var(--ease) both;
  }
  .player-line {
    animation: record-in 300ms var(--delay) var(--ease) backwards;
  }
  .me:after {
    content: '';
    pointer-events: none;
    position: absolute;
    inset: 0;
    background: linear-gradient(110deg, transparent 35%, #ffcd7621, transparent 65%);
    animation: sweep 620ms ease-out both;
  }
  .player-line.found {
    animation: located 550ms ease-out;
  }
}
@media (max-width: 760px) {
  .region {
    padding: 16px;
  }
  .result-grid {
    display: flex;
    flex-direction: column;
    gap: 18px;
  }
  .sidebar,
  .records {
    width: 100%;
    position: static;
  }
  .scope-rule {
    display: none;
  }
  .me {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    gap: 2px 10px;
    padding: 11px 13px;
  }
  .me-head {
    grid-column: 1;
    font-size: 12px;
  }
  .me-head img {
    width: 23px;
    height: 23px;
  }
  .position {
    display: contents;
  }
  .position > span {
    grid-column: 1;
    grid-row: 2;
  }
  .position span b,
  .position div strong {
    font-size: 31px;
  }
  .position div {
    grid-column: 2;
    grid-row: 1/3;
    align-self: center;
  }
  .position div strong {
    color: var(--gold);
  }
  .me-foot,
  .me > small,
  .no-rank {
    grid-column: 1/-1;
  }
  .me-foot {
    margin-top: 4px;
  }
  .records h2 {
    font-size: 18px;
  }
  .line,
  .specific .line {
    grid-template-columns: 26px minmax(0, 1fr) auto;
    gap: 8px;
    padding: 0 10px;
  }
  .player-line {
    min-height: 53px;
  }
  .set {
    display: none;
  }
  .who small {
    display: block;
    font-size: 11px;
  }
  .digit {
    font-size: 24px;
  }
  .records header small {
    font-size: 11px;
  }
}
</style>
