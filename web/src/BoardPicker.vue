<script setup lang="ts">
import { ref, watch } from 'vue'
import { api, useLoad, type Entry } from './api'
const props = defineProps<{ kind: string; selected: string }>()
const emit = defineEmits<{ close: []; select: [key: string, title: string] }>()
const categories = { global: '全部', artist: '歌手', album: '专辑', playlist: '歌单' }
const kind = ref(props.kind),
  query = ref(''),
  term = ref('')
watch(query, (value, _, cleanup) => {
  const timer = setTimeout(() => (term.value = value.trim()), 180)
  cleanup(() => clearTimeout(timer))
})
const { data, error, loading, reload } = useLoad(
  () =>
    api<{ entries: Entry[] }>(
      '/leaderboard/entries?' + new URLSearchParams({ kind: kind.value, term: term.value }),
      'GET',
      undefined,
      true,
    ),
  () => [kind.value, term.value],
)
function key(e: Entry) {
  return [e.source, e.storefront, e.kind, e.id].join(':')
}
</script>
<template>
  <RModal class="board-picker" title="选择专场" @close="emit('close')">
    <label class="search-field picker-search"
      ><RIcon name="search" /><input
        v-model="query"
        type="search"
        maxlength="80"
        aria-label="搜索歌手、专辑或歌单"
        placeholder="搜索歌手、专辑或歌单"
    /></label>
    <div class="choices" role="group" aria-label="专场类型">
      <button v-for="(name, k) in categories" :key="k" :aria-pressed="kind === k" @click="kind = k">
        {{ name }}
      </button>
    </div>
    <div class="options">
      <p v-if="loading || term !== query.trim()" role="status">正在查找专场…</p>
      <p v-else-if="error">{{ error }} <button @click="reload">重试</button></p>
      <p v-else-if="!data?.entries.length">没有匹配的专场，试试其他名称。</p>
      <button
        v-for="e in !loading && term === query.trim() ? data?.entries : []"
        :key="key(e)"
        class="option"
        @click="emit('select', key(e), e.title)"
      >
        <Artwork
          :url="e.artwork"
          :class="{ round: e.kind === 'artist' }"
          :fallback="e.kind === 'artist' ? 'artist' : 'disc'"
        /><span
          ><strong>{{ e.title }}</strong
          ><small
            >{{ e.kind === 'artist' ? '歌手' : e.kind === 'album' ? '专辑' : '歌单' }} ·
            {{ e.kind === 'album' ? e.subtitle + ' · ' : '' }}{{ e.storefront }}</small
          ></span
        ><RIcon :name="props.selected === key(e) ? 'ready' : 'next'" :size="14" />
      </button>
    </div>
  </RModal>
</template>
<style scoped>
.choices,
.option {
  display: flex;
  align-items: center;
  gap: 8px;
}
.picker-search {
  gap: 8px;
  min-height: 44px;
  background: #120f17;
  border-color: #625669;
  border-radius: 12px;
  padding: 0 12px;
}
.picker-search:focus-within {
  border-color: var(--lilac);
}
@media (forced-colors: active) {
  .picker-search:focus-within {
    outline: 2px solid Highlight;
  }
}
.choices {
  margin: 14px 0 6px;
}
.choices button {
  padding: 8px 14px;
  background: var(--raised);
  border-radius: 20px;
  font-size: 13px;
}
.choices [aria-pressed='true'] {
  background: var(--lilac);
  color: var(--ink);
}
.options {
  overflow: auto;
  min-height: 145px;
  max-height: min(42dvh, 380px);
}
.options p {
  color: var(--muted);
}
.option {
  width: 100%;
  text-align: left;
  padding: 8px 4px;
  border-bottom: 1px solid var(--edge);
}
.option .art {
  width: 40px;
  height: 40px;
  border-radius: 8px;
}
.option .round {
  border-radius: 50%;
}
.option strong,
.option small {
  display: block;
}
.option small {
  color: var(--muted);
}
.option > i {
  margin-left: auto;
}
.option:hover {
  background: #ffffff09;
}
@media (max-width: 760px) {
  dialog.board-picker {
    position: fixed;
    inset: auto 0 0;
    margin: 0;
    width: 100%;
    max-width: 100%;
    border-radius: 20px 20px 0 0;
    padding-bottom: env(safe-area-inset-bottom);
  }
}
</style>
