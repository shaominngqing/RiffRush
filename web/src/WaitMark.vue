<script setup lang="ts">
withDefaults(defineProps<{ kind?: 'beat' | 'vinyl'; size?: number }>(), {
  kind: 'beat',
  size: 40,
})
</script>

<template>
  <picture class="wait-mark" aria-hidden="true">
    <source media="(prefers-reduced-motion: reduce)" :srcset="'/assets/brand/wait/' + kind + '-still.webp'" />
    <img :src="'/assets/brand/wait/' + kind + '.webp'" alt="" :width="size" :height="size" />
  </picture>
</template>
