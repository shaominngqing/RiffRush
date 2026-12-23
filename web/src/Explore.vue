<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { api, favorites, useLoad, entryPath, message, type Entry, type Detail, type Directory } from './api'
import { settings, contentRevision } from './client-content'
import ListWait from './ListWait.vue'
const route = useRoute(),
  router = useRouter()
const tabs = [
  { kind: 'playlists', name: '歌单', icon: 'library' },
  { kind: 'artists', name: '歌手', icon: 'artist' },
  { kind: 'albums', name: '专辑', icon: 'album' },
]
const kind = computed(() => String(route.params.kind || settings.value.defaultTab))
const category = ref(''),
  term = ref(''),
  selectedRegion = ref<string>(),
  collection = ref('featured')
const region = computed({
  get: () => selectedRegion.value ?? settings.value.artistRegion,
  set: (v: string) => {
    selectedRegion.value = v
  },
})
watch(kind, () => {
  term.value = ''
  category.value = ''
  collection.value = 'featured'
})
type Browse = {
  entries: Entry[]
  categories?: string[]
  regions?: { code: string; name: string }[]
  notice?: string
}
const { data, error, loading, reload } = useLoad<Browse>(
  async () => {
    if (kind.value === 'library') return api('/me/playlists', 'GET', undefined, true)
    if (kind.value === 'albums') return api('/catalog/albums/discover?collection=' + collection.value)
    if (kind.value === 'artists') {
      const results = await api<{
        featured: Entry[]
        popular: Entry[]
        regions: Browse['regions']
        notice?: string
      }>('/catalog/artists/discover?storefront=' + region.value)
      return {
        entries: collection.value === 'chart' ? results.popular : results.featured,
        regions: results.regions,
        notice: collection.value === 'chart' ? results.notice : '',
      }
    }
    return api<Directory>('/catalog/playlists')
  },
  () => [kind.value, region.value, collection.value, contentRevision.value],
)
const entries = computed(() => {
  let list = data.value?.entries || []
  if (kind.value === 'library') {
    list = [
      ...new Map(
        [...list, ...favorites.value.filter((e) => e.kind === 'playlist')].map((e) => [entryPath(e), e]),
      ).values(),
    ]
  }
  const q = term.value.trim().toLocaleLowerCase()
  return list.filter(
    (e) =>
      (!category.value || e.tags?.includes(category.value)) &&
      [e.title, e.subtitle, ...(e.artists || [])].join(' ').toLocaleLowerCase().includes(q),
  )
})
const importing = ref(false),
  link = ref(''),
  importError = ref(''),
  busy = ref(false)
async function importList() {
  busy.value = true
  importError.value = ''
  try {
    const d = await api<Detail>('/me/playlists/import', 'POST', { text: link.value }, true)
    importing.value = false
    router.push(entryPath(d.entry))
  } catch (e) {
    importError.value = message(e)
  } finally {
    busy.value = false
  }
}
</script>
<template>
  <main class="shell page explore">
    <header class="page-head">
      <h1>{{ kind === 'library' ? '我的歌单' : '发现' }}</h1>
      <RouterLink v-if="kind !== 'library'" class="btn subtle" to="/discover/library"
        ><RIcon name="loved" />我的歌单</RouterLink
      >
      <button
        v-else
        class="btn primary"
        @click="
          importing = true;
          importError = ''
        "
      >
        导入歌单
      </button>
    </header>
    <div class="browse-layout">
      <nav aria-label="发现分类" class="browse-nav">
        <RouterLink
          v-for="t in tabs"
          :key="t.kind"
          :to="'/discover/' + t.kind"
          :class="{ active: t.kind === kind }"
          ><RIcon :name="t.icon" />{{ t.name }}</RouterLink
        >
      </nav>
      <section>
        <div class="browse-tools">
          <label class="search-field"
            ><RIcon name="search" /><input
              v-model="term"
              :placeholder="
                '在' + (kind === 'artists' ? '歌手' : kind === 'albums' ? '专辑' : '歌单') + '中查找'
              "
              aria-label="筛选当前列表"
          /></label>
          <select v-if="kind === 'artists' && collection === 'chart'" aria-label="歌手地区" v-model="region">
            <option
              v-for="r in data?.regions || [{ code: region, name: region }]"
              :key="r.code"
              :value="r.code"
            >
              {{ r.name }}
            </option>
          </select>
        </div>
        <div v-if="kind === 'playlists' && data?.categories?.length" class="chips">
          <button
            v-for="c in ['', ...data.categories]"
            :key="c"
            :aria-pressed="c === category"
            @click="category = c"
          >
            {{ c || '全部' }}
          </button>
        </div>
        <div v-if="kind === 'albums' || kind === 'artists'" class="chips">
          <button :aria-pressed="collection === 'featured'" @click="collection = 'featured'">
            精选{{ kind === 'albums' ? '专辑' : '歌手' }}</button
          ><button :aria-pressed="collection === 'chart'" @click="collection = 'chart'">地区热门</button>
        </div>
        <p v-if="data?.notice" class="hint">{{ data.notice }}</p>
        <div v-if="loading" class="pending-results"><ListWait label="正在读取列表…" /></div>
        <p v-else-if="error" class="state-text error" role="alert">
          {{ error }} <button class="link-button" @click="reload">重试</button>
        </p>
        <div v-else-if="entries.length" class="catalog-grid">
          <EntryCard v-for="e in entries" :key="entryPath(e)" :entry="e" />
        </div>
        <div v-else class="empty">
          <RIcon name="library" /><strong>{{
            kind === 'library' && !term ? '还没有收藏或导入的歌单' : '没有找到匹配的专场'
          }}</strong>
        </div>
      </section>
    </div>
  </main>
  <RModal v-if="importing" title="导入网易云歌单" @close="importing = false"
    ><form @submit.prevent="importList">
      <label class="field"
        >歌单分享链接<textarea
          v-model="link"
          placeholder="粘贴网易云音乐的歌单分享内容"
          required
          maxlength="4096"
        ></textarea>
      </label>
      <p v-if="importError" class="error" role="alert">{{ importError }}</p>
      <button class="btn primary full" :disabled="busy || !link.trim()">
        <WaitMark v-if="busy" :size="22" />
        {{ busy ? '导入中…' : '导入歌单' }}
      </button>
    </form></RModal
  >
</template>
