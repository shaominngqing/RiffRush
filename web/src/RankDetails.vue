<script setup lang="ts">
import type { Rank } from './api'
defineProps<{ player: Rank; title?: string }>()
defineEmits<{ close: [] }>()
const outcomes = { hit: '答对', miss: '答错', skip: '跳过', timeout: '超时' }
</script>
<template>
  <RModal :title="player.nickname + '的战绩'" @close="$emit('close')"
    ><h3>{{ title || player.setTitle }}</h3>
    <p>
      第 {{ player.rank }} 名 · {{ player.score.toFixed(1) }} 分 · 答对 {{ player.correct }}/{{
        player.questions || 10
      }}
      首
    </p>
    <p v-if="title && player.setTitle">得分专场 · {{ player.setTitle }}</p>
    <p v-if="player.elapsed != null">
      总用时 {{ (player.elapsed / 1000).toFixed(2) }} 秒<span v-if="player.finishedAt">
        · {{ new Date(player.finishedAt).toLocaleString('zh-CN') }}</span
      >
    </p>
    <slot />
    <div v-for="(round, i) in player.rounds" :key="i" class="review-row">
      <span>{{ round.title }}</span
      ><small>{{ outcomes[round.outcome] }} · {{ (round.elapsed / 1000).toFixed(2) }} 秒</small>
    </div></RModal
  >
</template>
