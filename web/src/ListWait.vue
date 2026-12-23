<script setup lang="ts">
import WaitMark from './WaitMark.vue'

defineProps<{ label: string; music?: boolean }>()
</script>

<template>
  <div class="list-wait" role="status">
    <div v-for="width in ['57%', '43%']" :key="width" class="placeholder-row" aria-hidden="true">
      <i class="cover"></i>
      <span class="lines"><i :style="{ width }"></i><i></i></span>
    </div>
    <div class="wait-status">
      <WaitMark :kind="music ? 'vinyl' : 'beat'" :size="music ? 88 : 72" />
      {{ label }}
    </div>
  </div>
</template>

<style scoped>
.list-wait {
  width: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 14px;
  padding: 12px 16px;
}
.placeholder-row {
  width: min(100%, 528px);
  display: flex;
  align-items: center;
  gap: 12px;
}
.placeholder-row:nth-child(2) { order: 1; }
.placeholder-row i {
  display: block;
  border-radius: 8px;
  background: color-mix(in srgb, var(--muted) 13%, transparent);
}
.cover { width: 42px; height: 42px; flex: none; }
.lines { flex: 1; }
.lines i { height: 9px; }
.lines i + i { width: 28%; height: 6px; margin-top: 6px; }
.wait-status {
  display: grid;
  justify-items: center;
  gap: 4px;
  color: var(--paper);
  text-align: center;
  font-size: .94rem;
}
</style>
