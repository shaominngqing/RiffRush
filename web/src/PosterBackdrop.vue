<script setup lang="ts">
import { onMounted, onBeforeUnmount, ref, watch } from 'vue'
import { asset } from './api'

const props = defineProps<{ url?: string; variant: 'song' | 'artist' | 'result' | 'album' | 'playlist' | 'tint' }>()
const edge = ref<HTMLCanvasElement>(),
  photo = ref<HTMLImageElement>()
const failed = ref(false)
const displayOnly = ref(false)
const color = ref('')
const light = ref(false)

function loaded(event: Event) {
  const image = event.currentTarget as HTMLImageElement
  if (!image.isConnected) return
  if (!displayOnly.value) {
    const strip = document.createElement('canvas')
    strip.width = 1
    strip.height = 16
    const ctx = strip.getContext('2d')
    if (ctx) {
      ctx.fillStyle = getComputedStyle(image).getPropertyValue('--panel').trim()
      ctx.fillRect(0, 0, 1, 16)
      ctx.imageSmoothingEnabled = false
      ctx.drawImage(image, 0, 0, Math.min(2, image.naturalWidth), image.naturalHeight, 0, 0, 1, 16)
      const pixels = ctx.getImageData(0, 0, 1, 16).data
      const rgb = [0, 1, 2].map(channel => {
        let sum = 0
        for (let y = 0; y < 16; y++) sum += pixels[y * 4 + channel]
        return Math.round(sum / 16)
      })
      color.value = `rgb(${rgb.join(' ')})`
      const [r, g, b] = rgb.map(n => n <= 10 ? n / 3294.6 : ((n / 255 + .055) / 1.055) ** 2.4)
      light.value = .2126 * r + .7152 * g + .0722 * b > .179
    }
  }
  drawEdges()
}

function imageError() {
  // Some artwork hosts permit display but disallow reading pixels.
  if (!displayOnly.value && new URL(asset(props.url), location.href).origin !== location.origin) {
    displayOnly.value = true
  } else {
    failed.value = true
  }
}

let observer: ResizeObserver | undefined

function drawEdges() {
  const canvas = edge.value,
    image = photo.value
  if (!canvas) return
  const w = canvas.clientWidth,
    h = canvas.clientHeight
  const ratio = window.devicePixelRatio
  canvas.width = Math.round(w * ratio)
  canvas.height = Math.round(h * ratio)
  const ctx = canvas.getContext('2d')
  if (!ctx || !image?.complete || !image.naturalWidth) return
  ctx.scale(ratio, ratio)
  const top = props.variant === 'result' ? 8 : props.variant === 'artist' ? -4 : 0
  const height = props.variant === 'artist' ? h * 1.27 : h - top
  image.style.setProperty('--photo-aspect', String(image.naturalWidth / image.naturalHeight))
  const scale = Math.min((w * 0.56) / image.naturalWidth, height / image.naturalHeight)
  const dw = image.naturalWidth * scale,
    dh = image.naturalHeight * scale
  const x = w * 0.72 - dw / 2,
    y = top + (height - dh) / 2
  // Only stretch the two outer pixel columns. The subject retains its proportions.
  ctx.drawImage(image, 0, 0, 1, image.naturalHeight, -8, -8, x + 9, h + 16)
  if (props.variant === 'album' || props.variant === 'tint') {
    ctx.drawImage(image, 0, 0, 1, image.naturalHeight, 0, 0, w, h)
    return
  }
  ctx.drawImage(image, x, y, dw, dh)
  ctx.drawImage(
    image,
    image.naturalWidth - 1,
    0,
    1,
    image.naturalHeight,
    x + dw - 1,
    -8,
    w - x - dw + 9,
    h + 16,
  )
}
watch(
  () => props.url,
  () => {
    failed.value = false
    displayOnly.value = false
    color.value = ''
    light.value = false
    const canvas = edge.value
    if (canvas) canvas.getContext('2d')?.clearRect(0, 0, canvas.width, canvas.height)
  },
)
onMounted(() => {
  observer = new ResizeObserver(drawEdges)
  observer.observe(edge.value!)
})
onBeforeUnmount(() => observer?.disconnect())
</script>
<template>
  <div class="poster-art" :class="['art-' + variant, { sampled: color, 'light-edge': light }]"
    :style="color ? { '--edge-color': color } : undefined" aria-hidden="true">
    <canvas ref="edge" class="poster-edges"></canvas>
    <img
      v-if="url && !failed"
      :key="asset(url) + displayOnly"
      ref="photo"
      :crossorigin="displayOnly ? undefined : 'anonymous'"
      class="poster-photo"
      :src="asset(url)"
      alt=""
      @load="loaded"
      @error="imageError"
    />
  </div>
</template>
<style scoped>
.poster-art {
  position: absolute;
  inset: 0;
  z-index: 0;
  isolation: isolate;
  overflow: hidden;
  container-type: size;
  pointer-events: none;
  background: var(--panel);
  --tone: rgb(0 0 0 / .68);
}
.poster-edges {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  filter: blur(6px);
}
.poster-photo {
  position: absolute;
  left: 72%;
  top: 50%;
  transform: translate(-50%, -50%);
  width: min(56cqw, calc(100cqh * var(--photo-aspect, 1)));
  height: auto;
  object-fit: contain;
  mask-image: linear-gradient(90deg, transparent, black 11% 93%, transparent);
}
.poster-art::before,
.poster-art::after {
  content: '';
  position: absolute;
  inset: 0;
  z-index: 1;
}
.sampled { --tone: color-mix(in srgb, var(--edge-color) 36%, black); }
.art-song.sampled { --tone: var(--edge-color); }
.poster-art::before {
  background: linear-gradient(90deg, var(--tone) 30%, color-mix(in srgb, var(--tone) 92%, transparent) 45%,
    color-mix(in srgb, var(--tone) 25%, transparent) 55%, transparent 63%);
}
.art-album .poster-photo, .art-tint .poster-photo { display: none; }
.art-album::before, .art-tint::before {
  background: linear-gradient(110deg, var(--tone) 30%, color-mix(in srgb, var(--tone) 78%, transparent));
}
.art-playlist .poster-photo {
  inset: 0 0 0 auto;
  width: 79%;
  height: 100%;
  object-fit: cover;
  transform: none;
  mask-image: none;
}
.art-tint::after { background: linear-gradient(0deg, var(--panel), transparent 65%); }
.art-artist .poster-photo {
  top: calc(63.5% - 4px);
  width: min(56cqw, calc(127cqh * var(--photo-aspect, 1)));
}
.art-result .poster-photo {
  top: calc(50% + 4px);
  width: min(56cqw, calc((100cqh - 8px) * var(--photo-aspect, 1)));
  mask-image:
    linear-gradient(90deg, transparent, black 18% 82%, transparent),
    linear-gradient(transparent, black 5.5% 83%, transparent);
  mask-composite: intersect;
}
.art-result::before {
  background: linear-gradient(90deg, var(--tone) 27%, color-mix(in srgb, var(--tone) 92%, transparent) 43%,
    color-mix(in srgb, var(--tone) 25%, transparent) 56%, transparent 67%);
}
.art-result::after {
  background: linear-gradient(0deg, var(--panel), transparent 26%);
}
</style>
