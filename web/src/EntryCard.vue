<script setup lang="ts">
import { entryPath, type Entry } from './api'
defineProps<{ entry: Entry; room?: boolean }>()
</script>
<template>
  <RouterLink class="entry-card" :to="{ path: entryPath(entry), query: room ? { room: '1' } : {} }">
    <div class="sleeve">
      <Artwork :url="entry.artwork" /><span class="cover-play"><RIcon name="play" :size="16" /></span>
    </div>
    <strong>{{ entry.title }}</strong>
    <small
      >{{ entry.kind === 'playlist' ? entry.tags?.[0] || '歌单' : entry.subtitle
      }}<template v-if="entry.playableCount != null"> · {{ entry.playableCount }} 首可玩</template></small
    >
  </RouterLink>
</template>
