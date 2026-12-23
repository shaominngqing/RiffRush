<script setup lang="ts">
import { ref } from 'vue'
import { api, useLoad } from './api'
defineEmits<{ close: [] }>()
const expanded = ref(false)
const { data, loading, error, reload } = useLoad(
  () => expanded.value ? api<{ email: string | null }>('/site/contact', 'GET', undefined, true) : Promise.resolve(null),
  () => expanded.value,
)
</script>

<template>
  <RModal title="关于 RiffRush" @close="$emit('close')">
    <p class="summary"><img src="/assets/brand/mark.svg" alt="" />听歌猜名 · 单人挑战与好友对战</p>
    <details @toggle="expanded = ($event.currentTarget as HTMLDetailsElement).open">
      <summary>查看联系邮箱</summary>
      <div v-if="expanded" class="contact" aria-live="polite">
        <span v-if="loading">正在加载…</span>
        <template v-else-if="error">{{ error }} <button @click="reload">重试</button></template>
        <a v-else-if="data?.email" :href="'mailto:' + data.email">{{ data.email }}</a>
        <span v-else>暂未设置联系邮箱</span>
      </div>
    </details>
  </RModal>
</template>

<style scoped>
.summary { display: flex; align-items: center; gap: 12px; margin: 16px 0 22px; color: #c5b9cf; font-size: 0.875rem; }
.summary img { width: 34px; }
details { border-top: 1px solid #403348; padding-top: 12px; }
summary { display: flex; align-items: center; justify-content: space-between; cursor: pointer; min-height: 40px; color: #d4c8df; font-size: 0.875rem; }
summary::-webkit-details-marker { display: none; }
summary::after { content: ''; width: 7px; height: 7px; border: solid #ad9ebb; border-width: 0 1.5px 1.5px 0; transform: rotate(45deg); }
details[open] summary::after { transform: rotate(225deg); }
.contact { margin-top: 6px; color: #ded2e7; overflow-wrap: anywhere; }
.contact a, .contact button { text-decoration: underline; }
</style>
