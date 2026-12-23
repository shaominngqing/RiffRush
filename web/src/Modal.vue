<script setup lang="ts">
import { onMounted, ref } from 'vue'
defineProps<{ title: string }>()
const emit = defineEmits<{ close: [] }>()
const box = ref<HTMLDialogElement>()
onMounted(() => box.value?.showModal())
</script>
<template>
  <dialog
    ref="box"
    :aria-label="title"
    @cancel.prevent="emit('close')"
    @click="$event.target === box && emit('close')"
  >
    <div class="dialog-inner">
      <header class="section-head">
        <h2>{{ title }}</h2>
        <button class="icon-button" aria-label="关闭" @click="emit('close')"><RIcon name="close" /></button>
      </header>
      <slot />
    </div>
  </dialog>
</template>
