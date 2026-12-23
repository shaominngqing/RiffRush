<script setup lang="ts">
import { computed } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import BoardPicker from './BoardPicker.vue'
import BoardResults from './BoardResults.vue'
import { settings } from './client-content'

const scopes = { global: '综合', artist: '歌手', album: '专辑', playlist: '歌单' } as const
const icons = { global: 'trophy', artist: 'artist', album: 'album', playlist: 'library' }
const times = { day: '今日', week: '本周', all: '全部时间' } as const
type Scope = keyof typeof scopes
type Period = keyof typeof times
const route = useRoute(),
  router = useRouter()
const entryKey = computed(() => (typeof route.query.entry === 'string' ? route.query.entry : ''))
const scope = computed<Scope>(() => {
  const kind = entryKey.value.split(':')[2] || String(route.query.scope)
  return Object.hasOwn(scopes, kind) ? (kind as Scope) : settings.value.boardScope
})
const period = computed<Period>(() =>
  Object.hasOwn(times, String(route.query.period))
    ? (route.query.period as Period)
    : settings.value.boardPeriod,
)
const entryTitle = computed(() => String(route.query.title || '专场'))
const title = computed(() =>
  entryKey.value
    ? entryTitle.value + '挑战榜'
    : scope.value === 'global'
      ? '综合榜'
      : scopes[scope.value] + '汇总榜',
)
const rule = computed(() =>
  entryKey.value
    ? '只收录「' + entryTitle.value + '」的经典抢答。'
    : {
        global: '收录完成十题的经典抢答，涵盖歌手、专辑和歌单。',
        artist: '合并歌手专场，取每位玩家在歌手挑战中的最佳单局。',
        album: '合并专辑专场，包括少于十题的短专辑。',
        playlist: '合并歌单专场，收录完成十题的经典抢答。',
      }[scope.value],
)
const panel = computed(() => route.query.panel)
function show(name: string) {
  router.push({ query: { ...route.query, panel: name }, state: { fromBoard: true } })
}
function close() {
  if (history.state.fromBoard) router.back()
  else router.replace({ query: { ...route.query, panel: undefined } })
}
function choose(key: string, name: string) {
  const query = { ...route.query, scope: key.split(':')[2], entry: key, title: name, player: undefined, panel: undefined }
  if (panel.value === 'sets' || route.query.player) router.replace({ query })
  else router.push({ query })
}
function changeScope(value: Scope) {
  router.push({
    query: { ...route.query, scope: value, entry: undefined, title: undefined, panel: undefined },
  })
}
function changeTime(value: Period) {
  router.push({ query: { ...route.query, period: value } })
}
</script>
<template>
  <main class="charts shell">
    <div class="phone-chart-bar">
      <RouterLink to="/" class="brand" aria-label="RiffRush 首页"><img src="/assets/brand/mark.svg" alt="" />RiffRush</RouterLink>
      <button @click="show('rules')">排名规则 ⓘ</button>
    </div>
    <header class="chart-hero">
      <div class="chart-copy">
        <small><RIcon name="bolt" :size="14" />经典抢答</small>
        <h1>排行榜</h1>
        <p>每位玩家取所选范围内的最佳单局</p>
      </div>
      <button class="rules-link" @click="show('rules')">排名规则 ⓘ</button>
    </header>
    <div class="controls">
      <div
        class="scopes"
        role="group"
        aria-label="榜单范围"
        :style="{ '--index': Object.keys(scopes).indexOf(scope) }"
      >
        <button
          v-for="(label, key) in scopes"
          :key="key"
          :aria-pressed="key === scope"
          @click="changeScope(key)"
        >
          <RIcon :name="icons[key]" :size="17" />{{ label }}
        </button>
        <span class="scope-line" aria-hidden="true"><i /></span>
      </div>
      <div class="refine">
        <div
          class="periods"
          role="group"
          aria-label="时间范围"
          :style="{ '--index': Object.keys(times).indexOf(period) }"
        >
          <span aria-hidden="true" class="time-slide" /><button
            v-for="(label, key) in times"
            :key="key"
            :aria-pressed="key === period"
            @click="changeTime(key)"
          >
            {{ label }}
          </button>
        </div>
        <div class="pick-group">
          <button :aria-label="entryKey ? '更换专场，当前为' + entryTitle : '查找专场'" @click="show('sets')">
            <RIcon name="search" :size="15" /><span>{{ entryKey ? entryTitle : '找专场' }}</span></button
          ><button v-if="entryKey" aria-label="清除专场筛选" @click="changeScope(scope)">
            <RIcon name="close" :size="12" />
          </button>
        </div>
      </div>
    </div>
    <BoardResults
      :key="[scope, entryKey, period].join('/')"
      :scope="entryKey || scope"
      :specific="!!entryKey"
      :period="period"
      :period-label="times[period]"
      :title="title"
      :rule="rule"
      @widen="changeTime('all')"
      @pick="show('sets')"
      @entry="choose"
    />
    <BoardPicker v-if="panel === 'sets'" :kind="scope" :selected="entryKey" @close="close" @select="choose" />
    <RModal v-if="panel === 'rules'" title="排名规则" @close="close"
      ><dl class="rules">
        <dt>榜单范围</dt>
        <dd>综合榜收录十题经典抢答。歌手、专辑、歌单各有汇总榜，专辑榜也收录短专辑。</dd>
        <dt>时间范围</dt>
        <dd>今日从 UTC+8 零点开始，本周从周一 0 点开始。每位玩家只占一个名次。</dd>
        <dt>同分怎么排</dt>
        <dd>同分时用时更短者优先，用时相同则先完成者优先。</dd>
      </dl></RModal
    >
  </main>
</template>
<style scoped>
.charts {
  max-width: 1140px;
  padding-top: 24px;
}
.phone-chart-bar { display: none; }
.chart-hero {
  position: relative;
  isolation: isolate;
  overflow: hidden;
  padding: 26px 32px;
  background: linear-gradient(105deg, #1a121f, #070712 72%);
  border-radius: 20px 20px 0 0;
}
.chart-hero:before {
  content: '';
  position: absolute;
  inset: 0 0 0 auto;
  width: min(59%, 580px);
  background: url('/assets/charts/turntable.webp') right 46% / cover;
  mask-image: linear-gradient(90deg, transparent, black 30%);
  z-index: -1;
}
.chart-copy small {
  display: flex;
  align-items: center;
  gap: 6px;
  color: #f5c5da;
  font-weight: 750;
}
.chart-copy small i {
  color: var(--pink);
}
.chart-copy h1 {
  font-size: clamp(34px, 5vw, 52px);
  line-height: 1.14;
  margin: 6px 0;
  letter-spacing: -2px;
}
.chart-copy p {
  color: var(--muted);
  font-size: 13px;
  margin: 0;
}
.rules-link {
  position: absolute;
  right: 12px;
  top: 12px;
  padding: 7px 11px;
  border-radius: 20px;
  background: #120e19d9;
  color: var(--paper);
  font-size: 12px;
}
.controls,
.refine,
.pick-group,
.pick-group button,
.scopes button {
  display: flex;
  align-items: center;
}
.controls {
  padding: 0 24px;
  justify-content: space-between;
  gap: 12px;
  background: #17131d;
  border-block: 1px solid #ffffff16;
}
.scopes,
.periods {
  position: relative;
  display: grid;
  isolation: isolate;
}
.scopes {
  grid-template-columns: repeat(4, minmax(0, 1fr));
  flex: 0 1 390px;
}
.scopes button {
  justify-content: center;
  gap: 7px;
  height: 62px;
  padding: 0 6px;
  font-weight: 700;
  color: var(--muted);
}
.scopes button[aria-pressed='true'] {
  color: var(--paper);
}
.scopes button[aria-pressed='true'] i {
  color: var(--pink);
}
.scope-line,
.time-slide {
  position: absolute;
  left: 0;
  pointer-events: none;
  transform: translateX(calc(var(--index) * 100%));
  transition: transform 380ms cubic-bezier(0.17, 0.89, 0.2, 1.12);
}
.scope-line {
  bottom: 0;
  width: 25%;
  display: grid;
  place-items: center;
}
.scope-line i {
  display: block;
  width: 58%;
  height: 3px;
  border-radius: 6px;
  background: #ff368a;
  box-shadow: 0 1px 9px #ff368a66;
}
.refine {
  gap: 12px;
}
.periods {
  grid-template-columns: repeat(3, 1fr);
  border: 3px solid #110d16;
  border-radius: 11px;
  background: #110d16;
}
.periods button {
  position: relative;
  z-index: 1;
  padding: 8px 9px;
  white-space: nowrap;
  color: var(--muted);
  font-size: 13px;
  font-weight: 650;
}
.periods button[aria-pressed='true'] {
  color: #201628;
}
.time-slide {
  width: 33.33333%;
  inset-block: 0;
  background: var(--lilac);
  border-radius: 8px;
}
.pick-group {
  background: #29222f;
  border: 1px solid #625368;
  border-radius: 11px;
  overflow: hidden;
}
.pick-group button {
  height: 38px;
  padding: 0 11px;
  gap: 6px;
  font-weight: 650;
  font-size: 13px;
}
.pick-group span {
  max-width: 105px;
  white-space: nowrap;
  text-overflow: ellipsis;
  overflow: hidden;
}
.pick-group button + button {
  padding: 0 9px;
  border-left: 1px solid var(--edge);
}
.rules dt {
  font-weight: 750;
  margin-top: 15px;
}
.rules dd {
  color: var(--muted);
  margin: 5px 0 0;
  line-height: 1.6;
}
@media (max-width: 700px) {
  .phone-chart-bar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0 16px;
    min-height: 44px;
  }
  .phone-chart-bar .brand { font-size: 19px; }
  .phone-chart-bar .brand img { width: 22px; height: 22px; }
  .phone-chart-bar button { min-height: 44px; background: none; color: var(--muted); font-size: 12px; }
  .chart-hero .rules-link { display: none; }
}
@media (max-width: 760px) {
  .charts {
    width: 100%;
    padding-top: 0;
  }
  .chart-hero {
    border-radius: 0;
    padding: 16px;
    min-height: 112px;
  }
  .chart-hero:before {
    width: 58%;
  }
  .controls {
    display: block;
    padding: 0 16px;
  }
  .scopes button {
    height: 46px;
    font-size: 14px;
  }
  .refine {
    justify-content: space-between;
    min-height: 58px;
    border-top: 1px solid #ffffff15;
  }
  .periods button {
    padding: 7px 9px;
    font-size: 12px;
  }
  .pick-group span {
    max-width: min(22vw, 105px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .scope-line,
  .time-slide {
    transition: none;
  }
}
</style>
