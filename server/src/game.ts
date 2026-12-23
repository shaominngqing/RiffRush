import { randomUUID, randomInt } from 'node:crypto';
import { makeQuestion, makeQuestions, shuffle, uniqueTracks, type Track, type CatalogEntry, type MusicCatalog, type Question, type Selection } from './catalog.js';
import { compare, type Profile, type RoundResult, type Store } from './store.js';

export class GameError extends Error { constructor(message: string, public status = 400) { super(message); } }
export type Award = { elapsed: number; base: number; combo: number; perfect: number };
export type Player = Profile & { streak?: number; award?: Award; ready: boolean; loaded: boolean; buffered: number; score: number; correct: number; elapsed: number; correctElapsed: number; choice: number | null; answered: boolean };
// Network transit may finish after the ten-second playing window.
const submissionGraceMs = 1500;
const roomIdleMs = 30 * 60 * 1000;
export type Game = {
  swap?: { revision: number; reserve: Track[] };
  lastContactAt?: number;
  createdAt?: number; rounds?: Record<string, RoundResult[]>;
  instantFeedback?: boolean; sharedClips?: true;
  classicVersion?: 2 | 3; mode: 'classic' | 'snippet'; clipSeconds: number;
  id: string; code: string | null; host: string; entry: CatalogEntry; players: Player[];
  phase: 'lobby' | 'loading' | 'playing' | 'reveal' | 'finished' | 'aborted';
  questions: Question[]; index: number; startsAt: number; deadline: number; changedAt: number;
  persisted: boolean; saveError: boolean; saving?: Promise<void>; message?: string;
};
export function points(correct: boolean, elapsed: number) {
  return correct ? (10000 - elapsed) / 10 : 0;
}
export class Games {
  readonly games = new Map<string, Game>();
  onChange: (game: Game) => void = () => {};
  constructor(private catalog: Pick<MusicCatalog, 'tracks'>, private store: Store, private now = Date.now) {}
  private player(p: Profile): Player { return { ...p, ready: false, loaded: false, buffered: 0, score: 0, correct: 0, elapsed: 0, correctElapsed: 0, choice: null, answered: false }; }
  async create(profile: Profile, selection: Selection, room: boolean, mode: Game['mode'] = 'classic', clipSeconds = 3, classicVersion: 2 | 3 = 3, instantFeedback = false, sharedClips = false, autoSwap = false) {
    const { entry, tracks } = await this.catalog.tracks(selection, profile.uid);
    // One active session per guest; finish/leave the previous match before starting another.
    if ([...this.games.values()].some(g => !['finished', 'aborted'].includes(g.phase) && g.players.some(p => p.uid === profile.uid)))
      throw new GameError('还有一局未结束，请先返回或退出上一局', 409);
    const lastPlayed = entry.kind === 'playlist' ? this.store.playlistLastPlayed(profile.uid, entry) : undefined;
    const questions = makeQuestions(tracks, entry.kind !== 'artist', lastPlayed);
    let code: string | null = null;
    if (room) { do { code = String(randomInt(100000, 1000000)); } while ([...this.games.values()].some(g => g.code === code)); }
    const g: Game = { createdAt: this.now(), rounds: {}, instantFeedback, classicVersion, mode, clipSeconds: mode === 'classic' ? 10 : clipSeconds, id: randomUUID(), code, host: profile.uid, entry, players: [this.player(profile)],
      phase: room ? 'lobby' : 'loading', questions, index: 0, startsAt: 0,
      deadline: this.now() + (room ? roomIdleMs : 180000), changedAt: this.now(), persisted: false, saveError: false };
    if (autoSwap) {
      const used = new Set(questions.map(q => q.track.previewUrl));
      const reserve = uniqueTracks(tracks).filter(t => {
        if (used.has(t.previewUrl)) return false;
        used.add(t.previewUrl);
        return true;
      });
      g.swap = { revision: 0, reserve: shuffle(reserve) };
    }
    if (room && sharedClips) g.sharedClips = true;
    this.games.set(g.id, g); this.onChange(g); return g;
  }
  get(id: string, uid: string) {
    const g = this.games.get(id);
    if (!g) throw new GameError('这局已结束或服务已重启，请重新开局', 404);
    if (!g.players.some(p => p.uid === uid)) throw new GameError('你不在这局游戏里', 403);
    if (g.mode === 'snippet') g.lastContactAt = this.now();
    return g;
  }
  join(code: string, profile: Profile, supportsSnippet = true, classicVersion = 3, supportsSharedClips = false, autoSwap = false) {
    const g = [...this.games.values()].find(g => g.code === code);
    if (!g) throw new GameError('没有找到这个房间，请检查房间码', 404);
    if (g.swap && !autoSwap) throw new GameError('请更新 RiffRush 后加入自动换歌房间', 409);
    if (g.sharedClips && !supportsSharedClips) throw new GameError('请更新 RiffRush 后再加入这个同步播放片段的房间', 409);
    if (g.mode === 'classic' && g.classicVersion === 3 && classicVersion < 3) throw new GameError('请更新 RiffRush 后再加入新版计分房间', 409);
    if (g.mode === 'snippet' && !supportsSnippet) throw new GameError('请更新 RiffRush 到 1.6 或更高版本再加入片段房间', 409);
    if (g.players.some(p => p.uid === profile.uid)) return g;
    if (g.phase !== 'lobby') throw new GameError('这局已经开始，等朋友下一局吧', 409);
    if (g.players.length >= 5) throw new GameError('房间已经满员', 409);
    if ([...this.games.values()].some(other => !['finished', 'aborted'].includes(other.phase) && other.players.some(p => p.uid === profile.uid)))
      throw new GameError('请先退出之前的对局', 409);
    g.players.push(this.player(profile)); this.onChange(g); return g;
  }
  ready(g: Game, uid: string, ready: boolean) {
    if (g.phase !== 'lobby') throw new GameError('房间已开始', 409);
    g.players.find(p => p.uid === uid)!.ready = ready; this.onChange(g);
  }
  start(g: Game, uid: string) {
    if (uid !== g.host) throw new GameError('由房主开始游戏', 403);
    if (g.phase !== 'lobby' || g.players.length < 2 || !g.players.every(p => p.ready)) throw new GameError('至少两人，且所有人都准备后才能开始');
    g.phase = 'loading'; g.deadline = this.now() + 180000; g.changedAt = this.now(); this.onChange(g);
  }
  loaded(g: Game, uid: string, index: number, buffered = 10) {
    if (['finished', 'aborted'].includes(g.phase)) return;
    const player = g.players.find(p => p.uid === uid)!;
    player.buffered = Math.max(player.buffered, buffered);
    player.loaded = player.buffered > g.index;
    if (g.phase === 'loading' && g.players.every(p => p.buffered > g.index)) {
      g.phase = 'playing'; g.startsAt = this.now() + (g.index === 0 ? 3000 : 700);
      g.deadline = g.mode === 'snippet' ? 0 : g.startsAt + 10000; g.changedAt = this.now();
    }
    this.onChange(g);
  }
  replaceAudio(g: Game, uid: string, index: number, url: string) {
    if (!g.swap || index < g.index || g.questions[index]?.track.previewUrl !== url ||
        ['finished', 'aborted'].includes(g.phase) || (index === g.index && g.phase === 'reveal')) return;
    // A reconnect can fail after a peer has already scored on the live question.
    if (index === g.index && g.phase === 'playing' && g.players.some(p => p.answered)) {
      if (g.mode === 'snippet' && !g.players.find(p => p.uid === uid)!.answered) this.answer(g, uid, index, -1);
      return;
    }
    const next = g.swap.reserve.pop();
    if (next) g.questions[index] = makeQuestion(next, g.questions.map(q => q.track));
    else if (g.questions.length === 1) {
      g.phase = 'aborted';
      g.message = '这个专场暂时没有可播放的试听';
    } else g.questions.splice(index, 1);
    g.swap.revision++;
    for (const p of g.players) {
      p.buffered = Math.min(p.buffered, index);
      p.loaded = p.buffered > g.index;
    }
    g.changedAt = this.now();
    if (g.index >= g.questions.length) {
      g.index = g.questions.length - 1;
      g.phase = 'finished';
      g.message = '可播放题目已完成';
      void this.persist(g);
    } else if (index === g.index && (g.phase === 'playing' || g.phase === 'loading')) {
      g.phase = 'loading';
      g.startsAt = 0;
      g.deadline = this.now() + 180000;
    }
    this.onChange(g);
  }
  answer(g: Game, uid: string, index: number, choice: number, tapElapsed?: number) {
    const p = g.players.find(p => p.uid === uid)!;
    if (choice === -1 && g.mode !== 'snippet') throw new GameError('经典模式不支持跳过');
    const now = this.now();
    if (g.index === index && p.answered && p.choice === choice && g.instantFeedback) return;
    if (index !== g.index || g.phase !== 'playing' || now < g.startsAt) throw new GameError('还没开始或这题已经结束', 409);
    if (p.answered) return;
    const timedAtTap = g.instantFeedback && tapElapsed !== undefined;
    const receivedElapsed = now - g.startsAt;
    if (g.mode === 'classic' && ((timedAtTap ? tapElapsed : receivedElapsed) >= 10000 || now >= g.deadline + (timedAtTap ? submissionGraceMs : 0))) {
      throw new GameError('这题时间到了', 409);
    }
    const elapsed = timedAtTap
      ? Math.min(receivedElapsed, Math.max(tapElapsed, receivedElapsed - submissionGraceMs))
      : receivedElapsed;
    p.choice = choice; p.answered = true; p.elapsed += elapsed; g.changedAt = now;
    const correct = choice === g.questions[index].correct;
    if (correct) { p.correct++; p.correctElapsed += elapsed; }
    p.streak = correct ? (p.streak ?? 0) + 1 : 0;
    const classic = g.mode === 'classic' && g.classicVersion === 3;
    const base = !correct ? 0 : g.mode === 'snippet' ? 1000 : classic ? points(true, elapsed) : 500 + Math.round(500 * (1 - elapsed / 10000));
    const combo = classic && p.streak >= 2 ? p.streak * 10 : 0;
    const perfect = classic && p.correct === 10 && g.questions.length === 10 ? 200 : 0;
    p.award = { elapsed, base, combo, perfect };
    p.score = (Math.round(p.score * 10) + Math.round(base * 10) + (combo + perfect) * 10) / 10;
    if (g.players.every(p => p.answered)) this.reveal(g);
    this.onChange(g);
  }
  private reveal(g: Game) {
    if (g.rounds) {
      const question = g.questions[g.index];
      for (const p of g.players) {
        const outcome = !p.answered ? 'timeout' : p.choice === -1 ? 'skip' : p.choice === question.correct ? 'hit' : 'miss';
        (g.rounds[p.uid] ??= []).push({ title: question.track.title, outcome, elapsed: p.answered ? p.award!.elapsed : 10000 });
      }
    }
    for (const p of g.players) if (!p.answered) {
      p.elapsed += 10000; p.answered = true; p.streak = 0;
      if (g.classicVersion === 3) p.award = { elapsed: 10000, base: 0, combo: 0, perfect: 0 };
    }
    g.phase = 'reveal'; g.deadline = this.now() + 2400; g.changedAt = this.now();
  }
  leave(g: Game, uid: string) {
    if (g.phase === 'lobby') {
      g.players = g.players.filter(p => p.uid !== uid);
      if (!g.players.length) { g.phase = 'aborted'; g.message = '房间已关闭'; }
      else if (g.host === uid) g.host = g.players[0].uid;
    } else if (!['finished', 'aborted'].includes(g.phase)) {
      g.phase = 'aborted'; g.message = g.code ? '有玩家离开，本局结束。重新创建房间再来一局吧。' : '已退出本局';
    }
    g.changedAt = this.now(); this.onChange(g);
  }
  async persist(g: Game) {
    if (g.persisted || g.phase !== 'finished') return;
    if (g.saving) return g.saving;
    g.saving = (async () => {
      try {
        await this.store.saveScores(g.players.map(({ uid, nickname, avatar, score, correct, elapsed, joinedAt }) => ({
          uid, nickname, avatar, score, correct, elapsed, joinedAt,
          rounds: g.rounds?.[uid], setTitle: g.entry.title, gameCreatedAt: g.createdAt,
          rules: g.mode === 'snippet' ? `snippet-v1-${g.clipSeconds}` : g.classicVersion === 3 ? 'classic-v3' : 'classic-v2',
          gameId: g.id, questions: g.questions.length, scope: `${g.entry.source}:${g.entry.storefront}:${g.entry.kind}:${g.entry.id}`, finishedAt: g.changedAt,
        })), g.entry);
        g.persisted = true; g.saveError = false;
      } catch (error) {
        g.saveError = true;
        console.error('Score persistence failed:', error instanceof Error ? error.message : String(error));
      }
      finally { g.saving = undefined; this.onChange(g); }
    })();
    return g.saving;
  }
  tick() {
    for (const g of this.games.values()) {
      const now = this.now();
      if (['finished', 'aborted'].includes(g.phase)) {
        if (now - g.changedAt > 3600000) this.games.delete(g.id);
        continue;
      }
      if (g.phase === 'playing' && g.mode === 'snippet') {
        // Both clients poll while in a match, including while replaying the same clip.
        if (now - Math.max(g.changedAt, g.lastContactAt ?? 0) < roomIdleMs) continue;
        g.phase = 'aborted'; g.message = '对局长时间无人连接，已结束'; g.changedAt = now;
        this.onChange(g);
        continue;
      }
      if (now < g.deadline + (g.phase === 'playing' && g.instantFeedback ? submissionGraceMs : 0)) continue;
      if (g.phase === 'playing') this.reveal(g);
      else if (g.phase === 'reveal') {
        if (g.index === g.questions.length - 1) { g.phase = 'finished'; g.changedAt = now; void this.persist(g); }
        else {
          g.index++;
          const buffered = g.players.every(p => p.buffered > g.index);
          g.phase = buffered ? 'playing' : 'loading'; g.startsAt = buffered ? now : 0;
          g.deadline = buffered && g.mode === 'snippet' ? 0 : now + (buffered ? 10000 : 180000); g.changedAt = now;
          for (const p of g.players) { p.answered = false; p.choice = null; delete p.award; }
        }
      } else { g.message = g.phase === 'lobby' ? '房间已过期' : '音频准备超时，请检查网络后重新开局'; g.phase = 'aborted'; g.changedAt = now; }
      this.onChange(g);
    }
  }
  snapshot(g: Game, uid: string) {
    const question = g.questions[g.index];
    const revealed = ['reveal', 'finished'].includes(g.phase);
    const personalAnswer = g.instantFeedback && g.phase === 'playing' && g.players.some(p => p.uid === uid && p.answered);
    return {
      classicVersion: g.classicVersion ?? 2, mode: g.mode, clipSeconds: g.clipSeconds, id: g.id, code: g.code, host: g.host, entry: g.entry, phase: g.phase, index: g.index,
      startsAt: g.startsAt, deadline: g.deadline, serverNow: this.now(), persisted: g.persisted,
      ...(g.sharedClips && { sharedClips: true }),
      audioRevision: g.swap?.revision,
      saveError: g.saveError, message: g.message,
      // Media only, never future titles/options/correct answers.
      audio: g.questions.map(q => ({ source: q.track.source, url: q.track.previewUrl })),
      players: g.players.map(p => {
        const personal = g.instantFeedback && p.uid === uid;
        const visible = g.phase !== 'playing' || personal;
        return { ...p, award: revealed || personal ? p.award : undefined,
          streak: revealed || personal ? p.streak ?? 0 : undefined,
          choice: p.uid === uid || revealed ? p.choice : null,
          correctElapsed: visible ? p.correctElapsed : 0, score: visible ? p.score : null,
          correct: visible ? p.correct : null };
      }),
      question: g.phase === 'lobby' ? null : { source: question.track.source, previewUrl: question.track.previewUrl,
        options: question.options, optionArtwork: question.optionArtwork, optionArtists: question.optionArtists, ...(personalAnswer ? { answerKey: question.correct } : {}), ...(revealed ? { correct: question.correct, track: question.track } : {}) },
      ...(g.phase === 'finished' && { rounds: g.rounds?.[uid], standing: g.persisted ? this.store.standing(g.id, uid) : undefined }),
      results: g.phase === 'finished' ? [...g.players].sort((a, b) => compare({ ...a, finishedAt: g.changedAt }, { ...b, finishedAt: g.changedAt })) : null,
    };
  }
}
