import { computed, ref, shallowRef } from 'vue'
import type { clientConfig } from '../../server/src/admin-content'
import { api, useLoad, type Directory } from './api'

type Content = ReturnType<typeof clientConfig>
const defaults: Content['settings'] = {
  homeBadge: 'BEAT MATCH · 听歌抢答',
  homeTitle: '听一段，猜歌名',
  homeSubtitle: '选一个专场，独自挑战或和好友一起猜。',
  homeArtwork: '',
  searchHint: '搜歌手、专辑、歌单或歌名',
  defaultTab: 'playlists',
  artistRegion: 'CN',
  chineseMarket: 'HK',
  otherMarket: 'US',
  defaultMode: 'classic',
  clipSeconds: 3,
  boardScope: 'global',
  boardPeriod: 'all',
  searchGroupLimit: 5,
  searchResultLimit: 40,
}
const initiallyLoaded = ref(false)
const config = shallowRef<Content>()
export const settings = computed(() => config.value?.settings ?? defaults)
export const siteIcpNumber = computed(() => config.value?.siteIcpNumber)
export const contentRevision = ref(0)
let pending: Promise<void> | undefined
export function refreshContent() {
  return (pending ??= api<Content>('/catalog/client-config')
    .then((value) => {
      config.value = value.version === 1 ? value : undefined
    })
    .catch(() => {
      /* Keep the last available settings while offline. */
    })
    .finally(() => {
      initiallyLoaded.value = true
      pending = undefined
    }))
}

export function usePlaylistPlacement(slot: 'home' | 'search') {
  const directory = useLoad(
    () => api<Directory>('/catalog/playlists'),
    () => contentRevision.value,
  )
  const entries = computed(() => {
    const list = directory.data.value?.entries
    if (!list || !initiallyLoaded.value) return undefined
    const ids = config.value?.placements[slot]
    if (!ids) return list.slice(0, slot === 'home' ? 4 : 6)
    const byId = new Map(list.map((entry) => [entry.id, entry]))
    return ids.flatMap((id) => byId.get(id) ?? [])
  })
  return { ...directory, entries }
}
