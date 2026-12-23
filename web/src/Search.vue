<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import ListWait from './ListWait.vue'
import { api, saved, entryPath, useLoad, type Entry } from './api'
import { settings, usePlaylistPlacement, contentRevision } from './client-content'
const route = useRoute(),
  room = computed(() => route.query.room === '1')
const term = ref(''),
  kind = ref('all'),
  query = ref('')
const kinds = [
  { id: 'all', title: '全部' },
  { id: 'artist', title: '歌手' },
  { id: 'album', title: '专辑' },
  { id: 'playlist', title: '歌单' },
]
const labels: Record<string, string> = {
  artist: '歌手',
  album: '专辑',
  playlist: '歌单',
  song: '通过歌名找歌手',
}
const { data: suggestions } = useLoad(
  () => api<{ entries: { kind: string; term: string }[] }>('/catalog/search/suggestions'),
  () => contentRevision.value,
)
const { entries: themes } = usePlaylistPlacement('search')
const history = ref(saved.read<string[]>('search-history', []))
const suggestionsList = computed(
  () => suggestions.value?.entries.filter((e) => e.kind === kind.value).map((e) => e.term) ?? [],
)
let timer = 0
watch(term, (value) => {
  clearTimeout(timer)
  query.value = ''
  timer = window.setTimeout(() => {
    query.value = value.trim()
  }, 320)
})
onBeforeUnmount(() => clearTimeout(timer))
const results = ref<Record<string, Entry[]>>({}),
  failures = ref<string[]>([]),
  pending = ref(0),
  retry = ref(0)
watch(
  [kind, query, retry, () => settings.value.chineseMarket, () => settings.value.otherMarket],
  ([filter, q], _, cleanup) => {
    let current = true
    cleanup(() => {
      current = false
    })
    results.value = {}
    failures.value = []
    pending.value = 0
    if (!q) return
    const groups = filter === 'all' ? Object.keys(labels) : [filter]
    const regions = /[\u4e00-\u9fff]/.test(q)
      ? [settings.value.chineseMarket, settings.value.otherMarket]
      : [settings.value.otherMarket, settings.value.chineseMarket]
    pending.value = groups.length
    for (const group of groups) {
      const lookup = async () => {
        for (const region of new Set(regions)) {
          const args = new URLSearchParams({ kind: group, term: q, storefront: region, artwork: 'false' })
          const { entries } = await api<{ entries: Entry[] }>('/catalog/search?' + args)
          if (entries.length || group === 'playlist') return entries
        }
        return []
      }
      lookup()
        .then((entries) => {
          if (current) results.value[group] = entries
        })
        .catch(() => {
          if (current) failures.value.push(group)
        })
        .finally(() => {
          if (current) pending.value--
        })
    }
  },
)
function remember() {
  if (query.value)
    saved.put('search-history', [query.value, ...history.value.filter((s) => s !== query.value)].slice(0, 6))
}
</script>
<template>
  <main class="shell page narrow">
    <RouterLink class="back-link" to="/"><RIcon name="next" />开玩</RouterLink>
    <h1>{{ room ? '为房间选专场' : '搜索专场' }}</h1>
    <form
      class="search-field big"
      @submit.prevent="
        query = term.trim();
        retry++
      "
    >
      <RIcon name="search" :size="24" /><input
        id="search-box"
        v-model="term"
        autofocus
        type="search"
        maxlength="80"
        :placeholder="settings.searchHint"
        aria-label="搜索专场"
      />
    </form>
    <div class="chips">
      <button v-for="k in kinds" :key="k.id" :aria-pressed="k.id === kind" @click="kind = k.id">
        {{ k.title }}
      </button>
    </div>
    <template v-if="!term.trim()">
      <template v-if="history.length">
        <h2>最近搜索</h2>
        <div class="chips">
          <button v-for="s in history" :key="s" @click="term = s">{{ s }}</button>
        </div>
      </template>
      <h2 v-if="suggestionsList.length">试着搜索</h2>
      <div class="chips">
        <button v-for="s in suggestionsList" :key="s" @click="term = s">{{ s }}</button>
      </div>
      <h2 v-if="themes?.length">精选歌单</h2>
      <div class="catalog-grid">
        <EntryCard v-for="e in themes" :key="e.id" :entry="e" :room="room" /></div
    ></template>
    <div v-else :class="{ 'pending-results': pending }">
      <section v-for="(label, k) in labels" :key="k">
        <template v-if="results[k]?.length"
          ><h2>{{ label }}</h2>
          <RouterLink
            v-for="e in results[k].slice(
              0,
              kind === 'all' ? settings.searchGroupLimit : settings.searchResultLimit,
            )"
            :key="entryPath(e)"
            class="row-link"
            :to="{ path: entryPath(e), query: room ? { room: '1' } : {} }"
            @click="remember"
            ><Artwork :url="e.artwork" /><span
              ><strong>{{ e.title }}</strong
              ><small>{{ e.subtitle }}</small></span
            ><RIcon name="next"
          /></RouterLink>
        </template>
      </section>
      <ListWait v-if="pending" label="正在搜索…" />
      <p v-if="failures.length" class="hint">
        {{ failures.map((k) => labels[k]).join('、') }}暂时无法连接。<button
          class="link-button"
          @click="retry++"
        >
          重试
        </button>
      </p>
      <p v-else-if="query && !pending && !Object.values(results).some((g) => g.length)" class="empty">
        没有找到相关专场，换一个关键词试试。
      </p>
    </div>
  </main>
</template>
