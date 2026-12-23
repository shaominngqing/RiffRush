<script setup lang="ts">
import { ref, watch } from 'vue'
import { asset } from './api'
const props = defineProps<{ url?: string; fallback?: string }>()
const failed = ref(false)
watch(
  () => props.url,
  () => (failed.value = false),
)
</script>
<template>
  <span class="art"
    ><img
      v-if="url && !failed"
      :src="asset(url)"
      alt=""
      decoding="async"
      loading="lazy"
      @error="failed = true" /><RIcon v-else :name="fallback || 'disc'" :size="30"
  /></span>
</template>
