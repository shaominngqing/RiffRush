<script setup lang="ts">
defineProps<{ name: string; size?: number }>()
</script>
<template>
  <i
    aria-hidden="true"
    class="glyph"
    :style="{
      '--icon': 'url(/assets/studio/glyphs/' + name + '.svg)',
      width: (size || 20) + 'px',
      height: (size || 20) + 'px',
    }"
  ></i>
</template>
