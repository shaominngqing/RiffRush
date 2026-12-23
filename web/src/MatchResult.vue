<script setup lang="ts">
import { computed } from 'vue'
import PosterBackdrop from './PosterBackdrop.vue'
import EntryRanks from './EntryRanks.vue'
import { entryPath, type Game } from './api'
import type { ReviewedRound } from './match'
const props = defineProps<{
  game: Game
  player: Game['players'][number]
  portrait?: string
  review: ReviewedRound[]
}>()
defineEmits<{ review: []; share: []; retrySave: [] }>()
const total = computed(() => props.game.audio.length),
  numCorrect = computed(() => props.player.correct || 0)
const grade = computed(() =>
  numCorrect.value === total.value
    ? 'Perfect!'
    : numCorrect.value / total.value >= 0.8
      ? 'On fire!'
      : numCorrect.value / total.value >= 0.5
        ? 'Nice run!'
        : 'Encore!',
)
const covers = computed(() => [...new Set(props.review.map((r) => r.artwork).filter(Boolean))].slice(0, 3))
const fastest = computed(() =>
  Math.min(...props.review.filter((r) => r.outcome === 'hit').map((r) => r.elapsed)),
)
const ranked = computed(
  () => props.game.mode === 'classic' && (props.game.entry.kind !== 'playlist' || total.value === 10),
)
const comparison = computed(() => {
  const s = props.game.standing,
    score = props.player.score
  if (!s || score == null) return ''
  if (s.previousScore == null) return '首次登上' + props.game.entry.title + '挑战榜，第 ' + s.rank + ' 名'
  const delta = score - s.previousScore
  if (delta > 0) return '刷新专场个人最佳，提升 ' + delta.toFixed(1) + ' 分'
  if (delta === 0) return s.personalBest ? '追平个人最佳，用时更短' : '追平专场个人最佳'
  return '距我的专场最佳还差 ' + (-delta).toFixed(1) + ' 分'
})
const kindLabel = computed(() =>
  props.game.entry.kind === 'artist' ? '歌手' : props.game.entry.kind === 'album' ? '专辑' : '歌单',
)
</script>
<template>
  <div v-if="numCorrect" aria-hidden="true" class="confetti">
    <i
      v-for="i in 48"
      :key="i"
      :style="{
        '--x': ((i * 47) % 101) + '%',
        '--drift': ((i * 31) % 140) - 70 + 'px',
        '--delay': ((i * 17) % 450) + 'ms',
        '--tint': ['#ffc857', '#ff2e7e', '#2ee8b6', '#e2d5fa'][i % 4],
      }"
    ></i>
  </div>
  <h1 class="result-title">挑战结算</h1>
  <div class="result-layout">
    <div>
      <div class="result-card">
        <header class="result-banner" :class="game.entry.kind">
          <PosterBackdrop
            v-if="game.entry.kind === 'artist'"
            variant="result"
            :url="portrait || game.entry.artwork"
          />
          <PosterBackdrop v-else variant="tint" :url="game.entry.artwork || covers[0]" />
          <Artwork
            v-if="game.entry.kind === 'album'"
            class="result-album"
            :url="game.entry.artwork || covers[0]"
          />
          <div class="result-heading">
            <small>{{ kindLabel }}挑战</small>
            <h2>{{ game.entry.title }}</h2>
            <div class="result-summary">
              <span v-if="game.entry.kind === 'artist' && covers.length" class="stack-covers">
                <Artwork v-for="url in covers.slice(0, 2)" :key="url" :url="url" />
              </span>
              <small>{{ numCorrect }} / {{ total }} 首答对</small>
            </div>
          </div>
          <div v-if="game.entry.kind === 'playlist'" class="stack-covers">
            <Artwork v-for="url in covers.length ? covers : [game.entry.artwork]" :key="url" :url="url" />
          </div>
        </header>
        <div class="result-body">
          <small class="measure-label">本次得分</small>
          <div class="result-scoreline">
            <strong class="result-score"
              >{{
                (player.score || 0).toLocaleString('en-US', {
                  minimumFractionDigits: 1,
                  maximumFractionDigits: 1,
                })
              }}<small> 分</small></strong
            ><b class="result-grade"
              >{{ grade }}<small v-if="player.award?.perfect">十题全对 +{{ player.award.perfect }}</small
              ><small v-else-if="numCorrect === total">全部答对</small></b
            >
          </div>
          <p v-if="comparison" class="run-comparison" :class="{ improved: game.standing?.personalBest }">
            {{ comparison }}
          </p>
          <div class="results-metrics">
            <div>
              <strong>{{ Math.round((numCorrect / total) * 100) }}%</strong><small>正确率</small>
            </div>
            <div>
              <strong>{{ Number.isFinite(fastest) ? (fastest / 1000).toFixed(2) + 's' : '—' }}</strong
              ><small>最快识别</small>
            </div>
            <div>
              <strong>{{
                numCorrect ? (player.correctElapsed / numCorrect / 1000).toFixed(2) + 's' : '—'
              }}</strong
              ><small>答对均时</small>
            </div>
          </div>
          <p v-if="game.standing" class="peer-comparison">
            <RIcon name="wave" :size="15" />
            {{
              game.standing.opponents < 10
                ? '本专场已有 ' + (game.standing.opponents + 1) + ' 人上榜'
                : game.standing.opponents + ' 位对手中，本次超过 ' + game.standing.beaten + ' 人的专场最佳'
            }}
          </p>
          <div class="result-sign">
            <span
              ><img class="avatar" :src="'/assets/avatars/' + player.avatar + '.webp'" alt="" />{{
                player.nickname
              }}
              · 你</span
            ><span class="brand small-brand"><img src="/assets/brand/mark.svg" alt="" />RiffRush</span>
          </div>
        </div>
      </div>
      <section v-if="game.code" class="result-players">
        <h2>房间排名</h2>
        <div v-for="(p, i) in game.results" :key="p.uid" class="review-row">
          <span>{{ i + 1 }}　{{ p.nickname }}</span
          ><strong>{{ p.score.toFixed(1) }} 分</strong>
        </div>
      </section>
      <p v-if="game.saveError" class="error">
        成绩保存失败。<button class="link-button" @click="$emit('retrySave')">重试</button>
      </p>
    </div>
    <div>
      <EntryRanks
        v-if="ranked && !game.saveError"
        :entry="game.entry"
        :version="game.classicVersion"
        :ready="game.persisted"
        :standing="game.standing"
        :run-id="game.id"
      />
      <button class="row-link review-link" @click="$emit('review')">
        <RIcon name="library" /><span
          ><strong>本局回顾</strong><small>{{ total }} 首歌曲 · 答对 {{ numCorrect }} 首</small></span
        ><RIcon name="next" />
      </button>
    </div>
  </div>
  <div class="game-actions result-actions">
    <RouterLink
      :to="{
        path: entryPath(game.entry),
        query: { mode: game.mode, seconds: game.clipSeconds, ...(game.code ? { room: '1' } : {}) },
      }"
      class="btn primary"
      ><RIcon name="replay" />再来一局</RouterLink
    ><button class="btn subtle" aria-label="分享成绩" @click="$emit('share')">
      <RIcon name="share" />
    </button>
  </div>
</template>
