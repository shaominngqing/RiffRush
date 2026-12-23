import { ref, shallowRef, watch, type Ref } from 'vue'
import type { CatalogEntry, CatalogDetail, Track } from '../../server/src/catalog'
import type { Games } from '../../server/src/game'
import type { Profile, BoardEntry } from '../../server/src/store-types'

export type { CatalogEntry as Entry, CatalogDetail as Detail, Track, Profile }
export type Game = ReturnType<Games['snapshot']>
export type Rank = BoardEntry & { rank: number }
export type Directory = { entries: CatalogEntry[]; categories: string[] }
export const apiBase = (import.meta.env.VITE_API_BASE || '/api').replace(/\/$/, '')
const prefix = 'riffrush.web.' + apiBase + '.'
export const saved = {
  read<T>(key: string, fallback: T): T {
    const value = localStorage.getItem(prefix + key)
    return value === null ? fallback : JSON.parse(value)
  },
  put(key: string, value: unknown) {
    localStorage.setItem(prefix + key, JSON.stringify(value))
  },
}
type Session = { sub: string; access_token: string }
let pendingSession: Promise<Session> | undefined
export class ApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message)
  }
}
async function request<T>(path: string, method: string, body?: unknown, token?: string): Promise<T> {
  const response = await fetch(apiBase + path, {
    method,
    signal: AbortSignal.timeout(30000),
    headers: {
      ...(body !== undefined && { 'Content-Type': 'application/json' }),
      ...(token && { Authorization: 'Bearer ' + token }),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  })
  if (!response.ok) {
    const detail = await response.json().catch(() => ({}))
    throw new ApiError(detail.message || '游戏服务暂时无法连接，请重试', response.status)
  }
  return response.json()
}
export function session(): Promise<Session> {
  const stored = saved.read<Session | null>('session', null)
  if (stored) return Promise.resolve(stored)
  return (pendingSession ??= (async () => {
    const health = await request<{ mode: string }>('/health', 'GET')
    const local = health.mode === 'local'
    const deviceId = local
      ? saved.read('device', '') ||
        Array.from(crypto.getRandomValues(new Uint8Array(16)), (b) => b.toString(16).padStart(2, '0')).join(
          '',
        )
      : undefined
    if (local) saved.put('device', deviceId)
    const result = await request<Session>(
      local ? '/dev/guest' : '/auth/guest',
      'POST',
      local ? { deviceId } : undefined,
    )
    saved.put('session', result)
    return result
  })().finally(() => {
    pendingSession = undefined
  }))
}
export async function api<T>(path: string, method = 'GET', body?: unknown, auth = false): Promise<T> {
  const token = auth ? (await session()).access_token : undefined
  return request<T>(path, method, body, token).catch(async (error) => {
    if (!token || !(error instanceof ApiError) || error.status !== 401) throw error
    if (saved.read<Session | null>('session', null)?.access_token === token) saved.put('session', null)
    return request<T>(path, method, body, (await session()).access_token)
  })
}
export function asset(url?: string) {
  return url?.startsWith('asset:assets/') ? '/' + url.slice(6) : url || ''
}
export function entryPath(entry: Pick<CatalogEntry, 'source' | 'storefront' | 'kind' | 'id'>) {
  return '/set/' + [entry.source, entry.storefront, entry.kind, entry.id].map(encodeURIComponent).join('/')
}
export const favorites = ref(saved.read<CatalogEntry[]>('favorites', []))
export const recent = ref(saved.read<CatalogEntry[]>('recent', []))
export const activeGame = ref(saved.read<string | null>('active', null))
export function rememberGame(id: string | null) {
  if (id === activeGame.value) return
  activeGame.value = id
  saved.put('active', id)
}
export function addRecent(entry: CatalogEntry) {
  recent.value = [entry, ...recent.value.filter((item) => entryPath(item) !== entryPath(entry))].slice(0, 8)
  saved.put('recent', recent.value)
}
export function favorite(entry: CatalogEntry) {
  const others = favorites.value.filter((item) => entryPath(item) !== entryPath(entry))
  favorites.value = others.length === favorites.value.length ? [entry, ...others] : others
  saved.put('favorites', favorites.value)
}
export const profile = ref(saved.read<Profile>('profile', { uid: '', nickname: '玩家', avatar: 0 }))
export function setProfile(player: Profile) {
  profile.value = player
  saved.put('profile', player)
}
export function message(error: unknown) {
  return error instanceof ApiError || (error instanceof Error && /[\u4e00-\u9fff]/.test(error.message))
    ? error.message
    : '连接中断，请检查网络后重试'
}
// Keep the last requested filter/search in charge of its view.
export function useLoad<T>(source: () => Promise<T>, key: () => unknown = () => true) {
  const data = shallowRef<T>()
  const error = ref(''),
    loading = ref(true),
    revision = ref(0)
  watch(
    [key, revision],
    async (_, __, cleanup) => {
      let current = true
      cleanup(() => {
        current = false
      })
      data.value = undefined
      error.value = ''
      loading.value = true
      try {
        const result = await source()
        if (current) data.value = result
      } catch (cause) {
        if (current) error.value = message(cause)
      } finally {
        if (current) loading.value = false
      }
    },
    { immediate: true },
  )
  return { data: data as Ref<T | undefined>, error, loading, reload: () => revision.value++ }
}
