<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref, watch } from 'vue'
import markSvg from '../../mobile/assets/brand/mark.svg?raw'

const props = defineProps<{ brand: HTMLImageElement | null }>()
const emit = defineEmits<{ finish: [] }>()
const screen = ref<HTMLCanvasElement | null>(null)
const opening = Math.random() < 0.5 ? 'dock' : 'play'
const duration = opening === 'dock' ? 1140 : 1080
const reduced = matchMedia('(prefers-reduced-motion: reduce)')
const [body, leg, pulse] = Array.from(
  new DOMParser().parseFromString(markSvg, 'image/svg+xml').querySelectorAll('path'),
  (path) => new Path2D(path.getAttribute('d')!),
)
let frame = 0
let observer: ResizeObserver
const finish = () => emit('finish')

const phase = (t: number, a: number, b: number) => Math.max(0, Math.min(1, (t - a) / (b - a)))
const ease = (x: number) => x * x * (3 - 2 * x)
const out = (x: number) => 1 - (1 - x) ** 3
const mix = (a: number, b: number, t: number) => a + (b - a) * t

function mark(c: CanvasRenderingContext2D, x: number, y: number, side: number, r = 1, k = 1, s = 1) {
  c.save()
  c.translate(x, y)
  c.scale(side / 100, side / 100)
  const pink = c.createLinearGradient(14, 14, 82, 66)
  pink.addColorStop(0, '#ff2e7e')
  pink.addColorStop(1, '#ff6b9d')
  const gold = c.createLinearGradient(42, 54, 88, 88)
  gold.addColorStop(0, '#ffe082')
  gold.addColorStop(1, '#ff9f1c')
  function piece(path: Path2D, fill: CanvasGradient, t: number, dx: number, dy: number, tilt: number) {
    const rest = t === 1 ? 0 : Math.exp(-7 * t) * Math.cos(8 * t)
    c.save()
    c.globalAlpha *= out(Math.min(1, t * 2.3))
    c.translate(dx * rest + 47, dy * rest + 51)
    c.rotate(tilt * rest)
    c.translate(-47, -51)
    c.fillStyle = fill
    c.fill(path, 'evenodd')
    c.restore()
  }
  piece(body, pink, r, -39, -13, -0.16)
  piece(leg, gold, k, 40, 34, 0.26)
  c.globalAlpha *= Math.min(1, s * 5)
  c.strokeStyle = c.fillStyle = '#2ee8b6'
  c.lineWidth = 5.5
  c.lineCap = 'round'
  c.setLineDash([35, 40])
  c.lineDashOffset = (1 - out(s)) * 35
  c.stroke(pulse)
  c.beginPath()
  c.arc(88, 60, 3.5 * out(phase(s, 0.43, 1)), 0, Math.PI * 2)
  c.fill()
  c.restore()
}

// Coordinates are relative to the centroid of the counter in the R.
function wedge(x: number, y: number, scale: number) {
  const path = new Path2D()
  path.moveTo(x - (17 / 3) * scale, y - 10 * scale)
  path.lineTo(x - (23 / 3) * scale, y + 10 * scale)
  path.lineTo(x + (40 / 3) * scale, y)
  path.closePath()
  return path
}

onMounted(() => {
  if (reduced.matches) return finish()
  const canvas = screen.value!,
    c = canvas.getContext('2d')
  if (!c) return finish()
  let w = 0,
    h = 0,
    ratio = 1
  let markBox: DOMRect,
    brandBox: DOMRect,
    fontSize = 30,
    tracking = 0
  function resize() {
    w = canvas.clientWidth
    h = canvas.clientHeight
    ratio = Math.min(2, window.devicePixelRatio)
    const bitmapWidth = Math.round(w * ratio),
      bitmapHeight = Math.round(h * ratio)
    if (canvas.width !== bitmapWidth || canvas.height !== bitmapHeight) {
      canvas.width = bitmapWidth
      canvas.height = bitmapHeight
    }
    const brand = props.brand?.parentElement
    markBox = props.brand?.getBoundingClientRect() ?? new DOMRect(20, 12, 37, 37)
    brandBox = brand?.getBoundingClientRect() ?? new DOMRect(20, 12, 170, 37)
    if (brand) {
      const style = getComputedStyle(brand)
      fontSize = parseFloat(style.fontSize)
      tracking = parseFloat(style.letterSpacing) || 0
    }
  }
  resize()
  observer = new ResizeObserver(resize)
  observer.observe(canvas)
  watch(
    () => props.brand,
    (image) => {
      if (image?.parentElement) observer.observe(image.parentElement)
    },
    { immediate: true },
  )
  reduced.addEventListener('change', finish)
  let start: number | undefined
  function draw(now: number) {
    const ctx = c!
    start ??= now
    const t = now - start
    if (t >= duration) return finish()
    ctx.setTransform(ratio, 0, 0, ratio, 0, 0)
    ctx.clearRect(0, 0, w, h)
    const u = Math.min(1.35, w / 390, h / 640)
    const x = (value: number) => w / 2 + (value - 195) * u
    const y = (value: number) => h / 2 + (value - 422) * u
    function halo(cx: number, cy: number, r: number, color: string) {
      const glow = ctx.createRadialGradient(cx, cy, 0, cx, cy, r)
      glow.addColorStop(0, color)
      glow.addColorStop(1, 'transparent')
      ctx.fillStyle = glow
      ctx.fillRect(0, 0, w, h)
    }
    function word(
      cx: number,
      cy: number,
      size: number,
      alpha: number,
      align: CanvasTextAlign,
      spacing = 0,
    ) {
      ctx.save()
      ctx.font = '800 ' + size + 'px "Rush Display", sans-serif'
      ctx.letterSpacing = spacing + 'px'
      ctx.textAlign = align
      // Center the cap-height on the same line box as the header wordmark.
      ctx.textBaseline = 'middle'
      ctx.fillStyle = '#f9f6ff'
      ctx.globalAlpha = alpha
      ctx.fillText('RiffRush', cx, cy)
      ctx.restore()
    }
    if (opening === 'dock') {
      const drift = ease(phase(t, 650, 1090)),
        release = ease(phase(t, 685, 1030)),
        handoff = ease(phase(t, 1010, 1140))
      const wordX =
        mix(w / 2, (markBox.right + 5 + brandBox.right) / 2, drift) + 40 * u * Math.sin(Math.PI * drift)
      const wordY = mix(y(485), brandBox.y + brandBox.height / 2, ease(phase(t, 700, 1100)))
      const edge = wordY + (30 - 155 * handoff) * u
      const curtain = ctx.createLinearGradient(0, edge, 0, edge + 120 * u)
      curtain.addColorStop(0, 'rgba(9,7,18,' + (1 - handoff) + ')')
      curtain.addColorStop(1, 'rgba(9,7,18,' + (1 - release) * (1 - handoff) + ')')
      ctx.fillStyle = curtain
      ctx.fillRect(0, 0, w, h)
      halo(x(183), y(385), 221 * u, 'rgba(115,37,76,' + 0.3 * (1 - release) + ')')
      const hit = phase(t, 145, 425)
      if (hit > 0 && hit < 1) {
        ctx.save()
        ctx.translate(x(192), y(403))
        ctx.scale(u, u)
        ctx.rotate(0.23)
        ctx.lineCap = 'round'
        ctx.lineWidth = 2.5
        ctx.globalAlpha = 0.62 * Math.sin(Math.PI * hit)
        for (const [dy, length, color] of [
          [-14, 36, '#f72b79'],
          [-5, 21, '#ff78a4'],
        ] as const) {
          const end = -87 + 48 * out(hit)
          ctx.strokeStyle = color
          ctx.beginPath()
          ctx.moveTo(end - length * (1 - hit), dy)
          ctx.lineTo(end, dy)
          ctx.stroke()
        }
        ctx.restore()
      }
      ctx.globalAlpha = 1 - handoff
      mark(
        ctx,
        mix(x(107), markBox.x, drift) - 13 * u * Math.sin(Math.PI * drift),
        mix(y(295), markBox.y, drift),
        mix(168 * u, markBox.width, drift),
        phase(t, 0, 315),
        phase(t, 85, 390),
        phase(t, 245, 515),
      )
      ctx.globalAlpha = 1
      const enter = out(phase(t, 170, 430))
      word(
        wordX,
        wordY + 14 * u * (1 - enter),
        mix(51 * u, fontSize, drift),
        enter * (1 - handoff),
        'center',
        drift * tracking,
      )
    } else {
      const settle = out(phase(t, 0, 340)),
        side = mix(187, 201, settle) * u
      const left = x(42),
        top = y(271 + 13 * (1 - settle))
      const p = ease(phase(t, 475, 1080))
      const hole = wedge(
        mix(left + ((44 + 2 / 3) * side) / 100, w / 2, p),
        mix(top + (39 * side) / 100, h / 2, p),
        side / 100 + (Math.max(w, h) / 7) * p * p,
      )
      ctx.fillStyle = '#170e22'
      ctx.fillRect(0, 0, w, h)
      halo(x(115), y(363), 310 * u, 'rgba(99,34,64,.5)')
      ctx.lineJoin = 'round'
      for (const [i, alpha] of [0.34, 0.2, 0.11].entries()) {
        ctx.strokeStyle = 'rgba(255,105,156,' + alpha + ')'
        ctx.lineWidth = (i === 0 ? 1.6 : 1.2) * u
        ctx.stroke(wedge(x(247 + 8 * (1 - settle)), y(396), (24 + i * 2.8) * u))
      }
      mark(ctx, left, top, side)
      const lift = out(phase(t, 40, 315))
      word(x(63), y(483 + 16 * (1 - lift)), 57 * u, lift, 'left')
      ctx.textBaseline = 'middle'
      ctx.font = '500 ' + 15 * u + 'px system-ui, sans-serif'
      ctx.fillStyle = 'rgba(221,201,218,' + phase(t, 125, 345) + ')'
      ctx.fillText('听见旋律 · 抢先一步', x(65), y(532))
      ctx.save()
      ctx.globalCompositeOperation = 'destination-out'
      ctx.fillStyle = 'rgba(0,0,0,' + phase(t, 395, 585) + ')'
      ctx.fill(hole)
      ctx.restore()
      const rim = Math.sin(Math.PI * phase(t, 395, 920))
      if (rim > 0.001) {
        ctx.lineWidth = 2.2 * u * rim
        ctx.strokeStyle = 'rgba(46,232,182,' + 0.85 * rim + ')'
        ctx.stroke(hole)
      }
    }
    frame = requestAnimationFrame(draw)
  }
  draw(performance.now())
})
onBeforeUnmount(() => {
  cancelAnimationFrame(frame)
  observer?.disconnect()
  reduced.removeEventListener('change', finish)
})
</script>

<template>
  <button class="opening" :data-opening="opening" aria-label="进入 RiffRush" @click="finish">
    <canvas ref="screen" aria-hidden="true" />
  </button>
</template>

<style scoped>
.opening {
  position: fixed;
  inset: 0;
  z-index: 10;
  width: 100%;
  height: 100%;
  padding: 0;
  border: 0;
  background: transparent;
}
canvas {
  display: block;
  width: 100%;
  height: 100%;
}
</style>
