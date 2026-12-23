<script setup lang="ts">
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { api, message, favorites, recent, activeGame, entryPath, rememberGame, type Game } from './api'
import { unlockAudio } from './audio'
import PosterBackdrop from './PosterBackdrop.vue'
import { settings, siteIcpNumber, usePlaylistPlacement } from './client-content'
const router = useRouter()
const { entries, error: directoryError, reload } = usePlaylistPlacement('home')
const failedArtwork = ref('')
const modal = ref(''),
  code = ref(''),
  error = ref(''),
  busy = ref(false)
const collections = computed(() => favorites.value.filter((e) => e.kind !== 'playlist'))
function openJoin() {
  code.value = ''
  error.value = ''
  modal.value = 'join'
}
async function join() {
  if (!/^\d{6}$/.test(code.value) || busy.value) return
  unlockAudio()
  busy.value = true
  error.value = ''
  try {
    const game = await api<Game>(
      '/rooms/join',
      'POST',
      { code: code.value, supportsSnippet: true, classicVersion: 3, supportsSharedClips: true, autoSwap: true },
      true,
    )
    rememberGame(game.id)
    modal.value = ''
    await router.push('/game/' + game.id)
  } catch (cause) {
    error.value = message(cause)
  } finally {
    busy.value = false
  }
}
</script>
<template>
  <main class="shell home">
    <div v-if="activeGame" class="resume">
      <RIcon name="replay" /><strong>还有一局未结束</strong
      ><RouterLink :to="'/game/' + activeGame" @click="unlockAudio">继续上一局</RouterLink>
    </div>
    <section class="hero">
      <PosterBackdrop v-if="settings.homeArtwork && failedArtwork !== settings.homeArtwork"
        class="home-art-tint" variant="tint" :url="settings.homeArtwork" />
      <div class="hero-image">
        <img
          v-if="settings.homeArtwork && failedArtwork !== settings.homeArtwork"
          :key="settings.homeArtwork"
          :src="settings.homeArtwork"
          alt=""
          @error="failedArtwork = settings.homeArtwork"
        />
      </div>
      <div class="hero-copy">
        <span class="beat-badge"
          ><i class="eq"><b></b><b></b><b></b><b></b></i> {{ settings.homeBadge }}</span
        >
        <h1>{{ settings.homeTitle }}</h1>
        <p v-if="settings.homeSubtitle">{{ settings.homeSubtitle }}</p>
        <RouterLink to="/search" class="hero-search"
          ><RIcon name="search" :size="21" /><span>{{ settings.searchHint }}</span
          ><kbd>/</kbd></RouterLink
        >
      </div>
    </section>
    <div class="home-layout">
      <section v-if="!entries || entries.length" class="featured">
        <header class="section-head">
          <h2>精选歌单</h2>
          <RouterLink class="text-link" to="/discover/playlists"
            >全部歌单 <RIcon name="next" :size="14"
          /></RouterLink>
        </header>
        <div v-if="entries" class="featured-grid">
          <EntryCard v-for="entry in entries" :key="entry.id" :entry="entry" />
        </div>
        <p v-else-if="directoryError" role="alert">
          {{ directoryError }} <button class="link-button" @click="reload">重试</button>
        </p>
        <div v-else class="featured-grid" aria-label="正在加载歌单">
          <div class="skeleton" v-for="i in 4" :key="i"></div>
        </div>
      </section>
      <aside class="home-side">
        <header class="section-head">
          <h2>好友对战</h2>
          <span class="side-note">2–5 人同场抢答</span>
        </header>
        <div class="room-actions">
          <RouterLink class="action-card" to="/search?room=1"
            ><i class="action-icon pink"><RIcon name="create" :size="23" /></i
            ><span><strong>创建房间</strong><small>选个专场，邀请朋友</small></span
            ><RIcon name="next" :size="15"
          /></RouterLink>
          <button class="action-card" @click="openJoin">
            <i class="action-icon mint"><RIcon name="join" :size="23" /></i
            ><span><strong>加入房间</strong><small>输入朋友的房间码</small></span
            ><RIcon name="next" :size="15" />
          </button>
        </div>
        <button class="action-card collection-button" @click="modal = 'favorites'">
          <i class="action-icon gold"><RIcon name="library" :size="23" /></i
          ><span><strong>收藏的专场</strong><small>歌手与专辑</small></span
          ><RIcon name="next" :size="15" />
        </button>
      </aside>
    </div>
    <section v-if="recent.length" class="recents">
      <h2>最近玩过</h2>
      <div class="recent-list">
        <RouterLink v-for="entry in recent" :key="entryPath(entry)" class="row-link" :to="entryPath(entry)"
          ><Artwork :url="entry.artwork" /><span
            ><strong>{{ entry.title }}</strong
            ><small>{{ entry.subtitle }}</small></span
          ><RIcon name="play"
        /></RouterLink>
      </div>
    </section>
  </main>
  <footer v-if="siteIcpNumber" class="filing">
    <a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener">{{ siteIcpNumber }}</a>
  </footer>
  <RModal v-if="modal === 'join'" title="加入朋友的房间" @close="modal = ''"
    ><form @submit.prevent="join">
      <label class="field"
        >6 位房间码<input
          autofocus
          v-model="code"
          inputmode="numeric"
          pattern="[0-9]{6}"
          maxlength="6"
          class="code-input"
          placeholder="000000"
          @input="code = code.replace(/\D/g, '')"
      /></label>
      <p v-if="error" role="alert" class="error">{{ error }}</p>
      <button class="btn mint full" :disabled="busy || code.length !== 6">
        {{ busy ? '加入中…' : '加入房间' }}
      </button>
    </form>
  </RModal>
  <RModal v-if="modal === 'favorites'" title="收藏的专场" @close="modal = ''">
    <div v-if="!collections.length" class="empty">
      <RIcon name="love" /><strong>还没有收藏的专场</strong>
      <p>在歌手或专辑专场点爱心，就能收藏到这里。</p>
      <RouterLink to="/discover/artists" class="btn subtle">发现歌手</RouterLink>
    </div>
    <RouterLink v-for="entry in collections" :key="entryPath(entry)" :to="entryPath(entry)" class="row-link"
      ><Artwork :url="entry.artwork" /><span>{{ entry.title }}</span
      ><RIcon name="next"
    /></RouterLink>
  </RModal>
</template>

<style scoped>
:global(#app:has(> main.home)) {
  display: flex;
  flex-direction: column;
  min-height: 100svh;
}
main.home { flex: 1; padding-bottom: 32px; }
.filing {
  padding: 12px 0 15px;
  text-align: center;
  font-size: 0.75rem;
  color: #9e94ac;
}
.filing a:hover { text-decoration: underline; }
@media (max-width: 700px) {
  .filing { padding-bottom: calc(90px + env(safe-area-inset-bottom)); }
  main.home:not(:has(+ .filing)) { padding-bottom: calc(96px + env(safe-area-inset-bottom)); }
}
</style>
