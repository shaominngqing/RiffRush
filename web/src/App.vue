<script setup lang="ts">
import { computed, onMounted, onBeforeUnmount, ref, watch } from 'vue'
import About from './About.vue'
import OpeningSplash from './OpeningSplash.vue'
import { useRoute, useRouter } from 'vue-router'
import { api, profile, setProfile, message, type Profile } from './api'
const route = useRoute(),
  router = useRouter()
const gaming = computed(() => route.path.startsWith('/game/'))
const nav = [
  { path: '/', label: '开玩', icon: 'play' },
  { path: '/discover', label: '发现', icon: 'library' },
  { path: '/charts', label: '排行榜', icon: 'trophy' },
]
const launching = ref(
  !matchMedia('(prefers-reduced-motion: reduce)').matches && (!location.hash || location.hash === '#/'),
)
const brandMark = ref<HTMLImageElement | null>(null)
watch(() => route.path, path => {
  if (path !== '/') launching.value = false
})
const panel = ref<'profile' | 'about' | null>(null),
  nickname = ref(''),
  avatar = ref(0),
  busy = ref(false),
  error = ref('')
function edit() {
  nickname.value = profile.value.nickname
  avatar.value = profile.value.avatar
  error.value = ''
  panel.value = 'profile'
}
async function save() {
  busy.value = true
  error.value = ''
  try {
    setProfile(
      await api<Profile>(
        '/profile',
        'PUT',
        { nickname: nickname.value.trim(), avatar: avatar.value },
        true,
      ),
    )
    panel.value = null
  } catch (cause) {
    error.value = message(cause)
  } finally {
    busy.value = false
  }
}
function shortcut(event: KeyboardEvent) {
  if (
    event.key !== '/' ||
    gaming.value ||
    event.metaKey ||
    event.ctrlKey ||
    event.altKey ||
    document.querySelector('dialog[open]') ||
    (event.target as HTMLElement).closest('input,textarea,[contenteditable]')
  )
    return
  event.preventDefault()
  if (route.path === '/search') document.querySelector<HTMLInputElement>('#search-box')?.focus()
  else router.push('/search')
}
onMounted(() => {
  api<Profile>('/profile', 'GET', undefined, true)
    .then(setProfile)
    .catch(() => {})
  window.addEventListener('keydown', shortcut)
})
onBeforeUnmount(() => window.removeEventListener('keydown', shortcut))
</script>
<template>
  <OpeningSplash v-if="launching" :brand="brandMark" @finish="launching = false" />
  <header v-if="!gaming" class="topbar" :class="{ 'phone-hide': route.path !== '/' }">
    <div class="top-inner">
      <RouterLink to="/" class="brand" aria-label="RiffRush 首页"
        ><img ref="brandMark" src="/assets/brand/mark.svg" alt="" />RiffRush</RouterLink
      >
      <nav class="main-tabs top-nav" aria-label="主导航">
        <RouterLink
          v-for="n in nav"
          :key="n.path"
          :to="n.path"
          :class="{ active: n.path === '/' ? route.path === '/' : route.path.startsWith(n.path) }"
          ><RIcon :name="n.icon" :size="18" />{{ n.label }}</RouterLink
        >
      </nav>
      <div class="top-tools">
        <RouterLink to="/search" class="quick-search" aria-label="搜索专场"
          ><RIcon name="search" :size="17" /><span>搜索</span><kbd>/</kbd></RouterLink
        >
        <button class="player" title="修改昵称与头像" @click="edit">
          <img :src="'/assets/avatars/' + profile.avatar + '.webp'" alt="" /><span>{{
            profile.nickname
          }}</span>
        </button>
      </div>
    </div>
  </header>
  <RouterView v-slot="{ Component }"><component :is="Component" :key="gaming ? route.path : undefined" /></RouterView>
  <nav
    v-if="['/', '/charts'].includes(route.path) || route.path.startsWith('/discover')"
    class="main-tabs bottom-nav"
    aria-label="底部导航"
  >
    <RouterLink
      v-for="n in nav"
      :key="n.path"
      :to="n.path"
      :class="{ active: n.path === '/' ? route.path === '/' : route.path.startsWith(n.path) }"
      ><RIcon :name="n.icon" :size="24" />{{ n.label }}</RouterLink
    >
  </nav>
  <RModal v-if="panel === 'profile'" title="玩家资料" @close="panel = null"
    ><form @submit.prevent="save">
      <label class="field"
        >昵称<input v-model="nickname" maxlength="16" required autocomplete="nickname"
      /></label>
      <div class="field-label">选择头像</div>
      <div class="avatar-grid">
        <button
          type="button"
          v-for="i in 24"
          :key="i"
          :aria-label="'头像 ' + i"
          :aria-pressed="avatar === i - 1"
          @click="avatar = i - 1"
        >
          <img :src="'/assets/avatars/' + (i - 1) + '.webp'" alt="" />
        </button>
      </div>
      <p v-if="error" class="error" role="alert">{{ error }}</p>
      <button class="btn primary full" :disabled="busy || !nickname.trim()">
        {{ busy ? '保存中…' : '保存' }}
      </button>
    </form>
    <button type="button" class="about-link" @click="panel = 'about'">关于 RiffRush</button>
  </RModal>
  <About v-else-if="panel === 'about'" @close="panel = null" />
</template>

<style scoped>
.about-link {
  display: block;
  margin: 12px auto 0;
  padding: 6px 12px;
  color: var(--muted);
  font-size: 0.8125rem;
}
.about-link:hover { text-decoration: underline; }
</style>
