import type { DatabaseSync, SQLInputValue, SQLOutputValue } from 'node:sqlite';
import type { CatalogEntry, Track } from './catalog.js';
import type { Game, Player } from './game.js';
import type { RoundResult, Score } from './store-types.js';

type Row = Record<string, SQLOutputValue>;

// All SQL identifiers passed here are fixed code constants. Bind values from the domain objects.
function insert(db: DatabaseSync, table: string, columns: string, data: object, update = false) {
  const names = columns.split(' ');
  const row = data as Record<string, SQLInputValue | boolean | undefined>;
  const values = names.map(key => typeof row[key] === 'boolean' ? Number(row[key]) : (row[key] ?? null) as SQLInputValue);
  const conflict = update ? ' ON CONFLICT DO UPDATE SET ' + names.map(n => n + '=excluded.' + n).join(',') : '';
  return db.prepare('INSERT INTO ' + table + '(' + names + ') VALUES (' + names.map(() => '?') + ')' + conflict).run(...values);
}

// Optional domain fields use undefined; SQL NULL also represents two explicit nullable game fields.
function unpack<T>(row: Row, booleans: string[] = [], nullable: string[] = []): T {
  const result: Record<string, SQLOutputValue | boolean> =
    Object.fromEntries(Object.entries(row).filter(([key, value]) => value !== null || nullable.includes(key)));
  for (const key of booleans) if (result[key] !== undefined) result[key] = Boolean(result[key]);
  return result as T;
}

export function writeEntry(db: DatabaseSync, entryKey: string, entry: CatalogEntry) {
  insert(db, 'user_catalog_entries',
    'entryKey source storefront kind id title subtitle artwork sourceLabel trackCount recognizedCount playableCount personalPlayback published hasTags hasArtists hasPortraits',
    { ...entry, entryKey, hasTags: !!entry.tags, hasArtists: !!entry.artists, hasPortraits: !!entry.artistPortraits }, true);
  for (const table of ['user_entry_tags', 'user_entry_artists', 'user_entry_portraits']) {
    db.prepare('DELETE FROM ' + table + ' WHERE entryKey=?').run(entryKey);
  }
  entry.tags?.forEach((tag, i) => db.prepare('INSERT INTO user_entry_tags VALUES (?,?,?)').run(entryKey, i, tag));
  entry.artists?.forEach((name, i) => db.prepare('INSERT INTO user_entry_artists VALUES (?,?,?)').run(entryKey, i, name));
  entry.artistPortraits?.forEach((a, i) => db.prepare('INSERT INTO user_entry_portraits VALUES (?,?,?,?)').run(entryKey, i, a.name, a.artwork));
}
export function readEntry(db: DatabaseSync, key: SQLOutputValue): CatalogEntry {
  const { entryKey, hasTags, hasArtists, hasPortraits, ...fields } = db.prepare('SELECT * FROM user_catalog_entries WHERE entryKey=?').get(key)!;
  const entry = unpack<CatalogEntry>(fields, ['personalPlayback', 'published']);
  if (hasTags) entry.tags = db.prepare('SELECT tag FROM user_entry_tags WHERE entryKey=? ORDER BY position').all(entryKey).map(r => String(r.tag));
  if (hasArtists) entry.artists = db.prepare('SELECT name FROM user_entry_artists WHERE entryKey=? ORDER BY position').all(entryKey).map(r => String(r.name));
  if (hasPortraits) entry.artistPortraits = db.prepare('SELECT name,artwork FROM user_entry_portraits WHERE entryKey=? ORDER BY position').all(entryKey).map(r => ({
    name: String(r.name), artwork: String(r.artwork),
  }));
  return entry;
}

export function writeRoom(db: DatabaseSync, g: Game) {
  const entryKey = 'room:' + g.id;
  const fresh = !db.prepare('SELECT 1 FROM rooms WHERE id=?').get(g.id);
  if (fresh) writeEntry(db, entryKey, g.entry);
  insert(db, 'rooms', 'id code host entryKey phase qIndex startsAt deadline changedAt persisted saveError mode clipSeconds classicVersion createdAt instantFeedback message hasRounds',
    { ...g, entryKey, qIndex: g.index, hasRounds: !!g.rounds }, true);
  let rewriteFrom = fresh ? 0 : g.questions.length;
  if (g.swap && db.prepare('SELECT revision FROM room_audio_pool WHERE roomId=?').get(g.id)?.revision !== g.swap.revision) {
    db.prepare('INSERT OR REPLACE INTO room_audio_pool VALUES (?,?,?)').run(g.id, g.swap.revision, JSON.stringify(g.swap.reserve));
    const saved = db.prepare('SELECT previewUrl FROM room_questions WHERE roomId=? ORDER BY position').all(g.id);
    rewriteFrom = g.questions.findIndex((q, i) => q.track.previewUrl !== saved[i]?.previewUrl);
    if (rewriteFrom < 0) rewriteFrom = g.questions.length;
    db.prepare('DELETE FROM room_questions WHERE roomId=? AND position>=?').run(g.id, rewriteFrom);
  }
  g.questions.forEach((q, position) => {
    if (position < rewriteFrom) return;
    insert(db, 'room_questions', 'roomId position source trackId title artist artwork previewUrl correct',
      { ...q.track, roomId: g.id, position, trackId: q.track.id, correct: q.correct });
    if (g.sharedClips) db.prepare('INSERT INTO room_clip_starts(roomId,position) VALUES (?,?)').run(g.id, position);
    q.options.forEach((title, i) => db.prepare('INSERT INTO room_options(roomId,question,position,title,artwork,artist) VALUES (?,?,?,?,?,?)').run(g.id, position, i, title, q.optionArtwork?.[i] ?? null, q.optionArtists?.[i] ?? null));
  });
  db.prepare('DELETE FROM room_players WHERE roomId=?').run(g.id);
  g.players.forEach((p, position) => insert(db, 'room_players',
    'roomId position uid nickname avatar joinedAt streak ready loaded buffered score correct elapsed correctElapsed choice answered awardElapsed awardBase awardCombo awardPerfect',
    { ...p, roomId: g.id, position, awardElapsed: p.award?.elapsed, awardBase: p.award?.base, awardCombo: p.award?.combo, awardPerfect: p.award?.perfect }));
  db.prepare('DELETE FROM room_round_players WHERE roomId=?').run(g.id);
  for (const [uid, rounds] of Object.entries(g.rounds ?? {})) {
    db.prepare('INSERT INTO room_round_players VALUES (?,?)').run(g.id, uid);
    rounds.forEach((r, i) => db.prepare('INSERT INTO room_rounds VALUES (?,?,?,?,?,?)').run(g.id, uid, i, r.title, r.outcome, r.elapsed));
  }
  if (g.phase === 'finished' && g.entry.kind === 'artist') {
    db.prepare('INSERT OR REPLACE INTO artist_plays VALUES (?,?,?)').run(g.id, entryKey, g.changedAt);
  }
}
export function readRoom(db: DatabaseSync, row: Row): Game {
  const { entryKey, qIndex, hasRounds, ...fields } = row;
  const game = unpack<Game>(fields, ['persisted', 'saveError', 'instantFeedback'], ['code']);
  game.index = Number(qIndex);
  const swap = db.prepare('SELECT revision,reserve FROM room_audio_pool WHERE roomId=?').get(game.id);
  if (swap) game.swap = { revision: Number(swap.revision), reserve: JSON.parse(String(swap.reserve)) };
  if (db.prepare('SELECT 1 FROM room_clip_starts WHERE roomId=? LIMIT 1').get(game.id)) game.sharedClips = true;
  game.entry = readEntry(db, entryKey);
  game.players = db.prepare('SELECT * FROM room_players WHERE roomId=? ORDER BY position').all(game.id)
    .map(({ roomId, position, awardElapsed, awardBase, awardCombo, awardPerfect, ...r }) => {
      const p = unpack<Player>(r, ['ready', 'loaded', 'answered'], ['choice']);
      if (awardElapsed !== null) p.award = { elapsed: Number(awardElapsed), base: Number(awardBase), combo: Number(awardCombo), perfect: Number(awardPerfect) };
      return p;
    });
  const options = db.prepare('SELECT question,title,artwork,artist FROM room_options WHERE roomId=? ORDER BY question,position').all(game.id);
  game.questions = db.prepare('SELECT * FROM room_questions WHERE roomId=? ORDER BY position').all(game.id)
    .map(({ position, roomId, trackId, correct, ...track }) => {
      const choices = options.filter(o => o.question === position);
      return { correct: Number(correct), track: unpack<Track>({ ...track, id: trackId }),
        options: choices.map(o => String(o.title)),
        ...(choices.some(o => o.artist !== null) && { optionArtists: choices.map(o => String(o.artist ?? '')) }),
        ...(choices.some(o => o.artwork !== null) && { optionArtwork: choices.map(o => String(o.artwork ?? '')) }) };
    });
  if (hasRounds) {
    const members = db.prepare('SELECT uid FROM room_round_players WHERE roomId=?').all(game.id);
    game.rounds = Object.fromEntries(members.map(r => [r.uid, [] as RoundResult[]]));
    for (const { uid, ...r } of db.prepare('SELECT uid,title,outcome,elapsed FROM room_rounds WHERE roomId=? ORDER BY uid,position').all(game.id)) {
      game.rounds![String(uid)].push(unpack(r));
    }
  }
  return game;
}

export function writeResult(db: DatabaseSync, s: Score) {
  const result = insert(db, 'score_results',
    'gameId uid nickname avatar joinedAt rules scope questions score correct elapsed finishedAt setTitle gameCreatedAt hasRounds', { ...s, hasRounds: !!s.rounds });
  const id = result.lastInsertRowid;
  s.rounds?.forEach((r, i) => db.prepare('INSERT INTO score_rounds VALUES (?,?,?,?,?)').run(id, i, r.title, r.outcome, r.elapsed));
  return id;
}
export function readResult(db: DatabaseSync, row: Row): Score {
  const { resultId, hasRounds, ...fields } = row;
  const score = unpack<Score>(fields);
  if (hasRounds) score.rounds = db.prepare('SELECT title,outcome,elapsed FROM score_rounds WHERE resultId=? ORDER BY position')
    .all(resultId).map(r => unpack<RoundResult>(r));
  return score;
}
