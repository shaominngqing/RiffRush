<script setup lang="ts">
import type { Rank } from './api'
defineProps<{ rows: Rank[]; mine?: Rank | null; movement?: string }>()
defineEmits<{ select: [row: Rank] }>()
</script>
<template>
  <div class="entry-rank-table">
    <div class="entry-rank-labels"><span>名次</span><span>玩家</span><span>个人最佳分数</span></div>
    <button
      v-for="r in rows"
      :key="r.uid"
      :data-entry-rank="r.rank"
      class="entry-rank-row"
      :class="{ own: r.uid === mine?.uid, leader: r.rank === 1 }"
      @click="$emit('select', r)"
    >
      <b>{{ String(r.rank).padStart(2, '0') }}</b>
      <span class="rank-player"
        ><img class="avatar" alt="" :src="'/assets/avatars/' + r.avatar + '.webp'" />
        <span
          >{{ r.nickname }}{{ r.uid === mine?.uid ? ' · 你' : '' }}
          <small v-if="r.uid === mine?.uid">我的专场最佳{{ movement ? ' · ' + movement : '' }}</small>
        </span> </span
      ><strong>{{
        r.score.toLocaleString('en-US', { minimumFractionDigits: 1, maximumFractionDigits: 1 })
      }}</strong>
    </button>
  </div>
</template>
