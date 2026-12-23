import { DatabaseSync } from 'node:sqlite';
import { createHash, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { closeSync, existsSync, mkdirSync, openSync, readFileSync, readSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import { avatarCount, compare, periods, rankedScopes, type Store, type Profile, type Score, type RunStanding, type BoardEntry } from './store-types.js';
import { availableNames, nicknameKey, NicknameTaken } from './nicknames.js';
import type { CatalogDetail, CatalogEntry } from './catalog.js';
import { initializeMusicCatalog } from './catalog-database.js';
import type { Game } from './game.js';
import { readEntry, readResult, readRoom, writeEntry, writeResult, writeRoom } from './user-records.js';
import { saveImportedTracks } from './import-tracks.js';

interface OldLocalData {
  profiles: Record<string, Profile>;
  boards: Record<string, BoardEntry>;
  artistGames?: Record<string, { entry: CatalogEntry; finishedAt: number }>;
  imports?: Record<string, { uid: string; entry: CatalogEntry; updatedAt: number }>;
}

export function atomic<T>(db: DatabaseSync, fn: () => T): T {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}

export class SqliteStore implements Store {
  readonly db: DatabaseSync;
  constructor(path: string) {
    if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
    this.db = new DatabaseSync(path);
    try {
      this.db.exec('PRAGMA journal_mode=WAL; PRAGMA busy_timeout=5000; PRAGMA foreign_keys=ON;');
      atomic(this.db, () => this.initialize());
      initializeMusicCatalog(this.db);
    } catch (error) {
      this.db.close();
      throw error;
    }
  }

  private initialize() {
    const db = this.db;
    const legacy = ['profiles', 'rooms', 'games', 'leaderboard', 'playlist_imports'].filter(table =>
      db.prepare('PRAGMA table_info(' + table + ')').all().some(c => c.name === 'doc'));
    for (const table of legacy) db.exec('ALTER TABLE ' + table + ' RENAME TO legacy_' + table);
    db.exec(readFileSync(new URL('../sql/users.sql', import.meta.url), 'utf8'));
    const optionColumns = db.prepare('PRAGMA table_info(room_options)').all();
    for (const column of ['artwork', 'artist']) {
      if (!optionColumns.some(c => c.name === column)) db.exec('ALTER TABLE room_options ADD COLUMN ' + column + ' TEXT');
    }
    for (const table of legacy) {
      // Stream one table at a time. The old tables are dropped only if every write succeeds.
      for (const row of db.prepare('SELECT * FROM legacy_' + table).iterate()) {
        const doc = JSON.parse(String(row.doc));
        switch (table) {
          case 'profiles':
            this.putProfile(doc);
            break;
          case 'rooms':
            writeRoom(db, { ...doc, id: row.id });
            break;
          case 'games':
            db.prepare('INSERT INTO games VALUES (?,?,?)').run(row.gameId, row.uid, writeResult(db, doc));
            break;
          case 'leaderboard':
            this.importBoard(String(row.board), doc);
            break;
          case 'playlist_imports':
            this.putPlaylist(String(row.uid), doc, Boolean(row.published), Number(row.updatedAt));
            break;
        }
      }
      db.exec('DROP TABLE legacy_' + table);
    }
    const migration = 'entry-playlist-rankings-v1';
    if (!db.prepare('SELECT 1 FROM local_store_migrations WHERE name=?').get(migration)) {
      for (const row of db.prepare(`SELECT * FROM score_results WHERE scope LIKE '%:playlist:%'
          AND (rules IS NULL OR rules IN ('classic-v2','classic-v3'))
          AND (questions=10 OR (questions IS NULL AND EXISTS (SELECT 1 FROM leaderboard l
            WHERE l.resultId=score_results.resultId AND l.board LIKE '%:global:%')))`).iterate()) {
        const score = readResult(db, row);
        for (const period of periods(score.finishedAt))
          this.keepBest(`${score.rules ?? 'classic-v2'}:${score.scope}:${period}`, score, Number(row.resultId));
      }
      db.prepare('INSERT INTO local_store_migrations VALUES (?)').run(migration);
    }
  }
  private importBoard(board: string, entry: BoardEntry) {
    const { board: _board, ...score } = entry;
    const resultId = Number(this.resultId(score));
    this.keepBest(board, score, resultId);
    if (board.includes(':global:') && score.scope.includes(':playlist:') && (score.questions ?? 10) === 10 && !score.rules?.startsWith('snippet')) {
      this.keepBest(board.replace(':global:', ':' + score.scope + ':'), score, resultId);
    }
  }
  private resultId(score: Score) {
    const matches = this.db.prepare('SELECT * FROM score_results WHERE gameId=? AND uid=?')
      .all(score.gameId, score.uid);
    const fields = Object.fromEntries(Object.entries(score).filter(([, value]) => value !== undefined));
    const same = matches.find(r => isDeepStrictEqual(readResult(this.db, r), fields));
    return same?.resultId ?? writeResult(this.db, score);
  }
  protected importLocalFile(path: string) {
    if (!existsSync(path)) return;
    atomic(this.db, () => {
      const name = 'legacy-local-json';
      if (this.db.prepare('SELECT 1 FROM local_store_migrations WHERE name=?').get(name)) return;
      const data: OldLocalData = JSON.parse(readFileSync(path, 'utf8'));
      for (const p of Object.values(data.profiles)) this.putProfile(p);
      for (const entry of Object.values(data.boards)) this.importBoard(entry.board, entry);
      for (const [gameId, play] of Object.entries(data.artistGames ?? {})) {
        const key = 'room:' + gameId;
        writeEntry(this.db, key, play.entry);
        this.db.prepare('INSERT INTO artist_plays VALUES (?,?,?)').run(gameId, key, play.finishedAt);
      }
      for (const { uid, entry, updatedAt } of Object.values(data.imports ?? {})) {
        this.putPlaylist(uid, entry, entry.published, updatedAt);
      }
      this.db.prepare('INSERT INTO local_store_migrations VALUES (?)').run(name);
    });
  }

  playlists(uid: string): CatalogEntry[] {
    return this.db.prepare('SELECT entryKey,published FROM playlist_imports WHERE uid=? ORDER BY updatedAt DESC')
      .all(uid).map(row => ({ ...readEntry(this.db, row.entryKey), published: Boolean(row.published) }));
  }
  private putPlaylist(uid: string, entry: CatalogEntry, published: boolean | undefined, updatedAt: number) {
    const db = this.db, key = 'import:' + uid + ':' + entry.id;
    writeEntry(db, key, entry);
    const value = published === undefined ? null : Number(published);
    const saved = db.prepare(`INSERT INTO playlist_imports(uid,id,entryKey,published,updatedAt)
      VALUES (?,?,?,coalesce(?,0),?) ON CONFLICT(uid,id) DO UPDATE SET
      published=coalesce(?,playlist_imports.published), updatedAt=excluded.updatedAt RETURNING published`)
      .get(uid, entry.id, key, value, updatedAt, value);
    return { ...entry, published: Boolean(saved!.published) };
  }
  async savePlaylist(uid: string, entry: CatalogEntry, published?: boolean, detail?: CatalogDetail): Promise<CatalogEntry> {
    return atomic(this.db, () => {
      const saved = this.putPlaylist(uid, entry, published, Date.now());
      if (detail) saveImportedTracks(this.db, uid, entry.id, detail);
      return saved;
    });
  }
  refreshPlaylist(uid: string, detail: CatalogDetail) {
    atomic(this.db, () => {
      const id = detail.entry.id;
      const imported = this.db.prepare('SELECT updatedAt FROM playlist_imports WHERE uid=? AND id=?').get(uid, id);
      if (!imported) return;
      this.putPlaylist(uid, detail.entry, undefined, Number(imported.updatedAt));
      saveImportedTracks(this.db, uid, id, detail);
    });
  }

  private names(count: number) {
    const used = this.db.prepare('SELECT 1 FROM profiles WHERE nickname_key=?');
    return availableNames(this.db, name => !!used.get(nicknameKey(name)), count);
  }
  protected newProfile(uid: string): Profile {
    const profile = { uid, nickname: this.names(1)[0], avatar: randomInt(avatarCount), joinedAt: Date.now() };
    this.putProfile(profile);
    return profile;
  }
  private putProfile(p: Profile) {
    const key = nicknameKey(p.nickname);
    if (this.db.prepare('SELECT 1 FROM profiles WHERE nickname_key=? AND uid<>?').get(key, p.uid)) {
      throw new NicknameTaken(this.names(3));
    }
    this.db.prepare(`INSERT INTO profiles(uid,nickname_key,nickname,avatar,joinedAt) VALUES (?,?,?,?,?)
      ON CONFLICT(uid) DO UPDATE SET nickname_key=excluded.nickname_key,nickname=excluded.nickname,
      avatar=excluded.avatar,joinedAt=coalesce(excluded.joinedAt,profiles.joinedAt)`)
      .run(p.uid, key, p.nickname, p.avatar, p.joinedAt ?? null);
  }
  issueGuest() {
    return atomic(this.db, () => {
      const uid = 'bj-' + randomUUID(), token = randomBytes(32).toString('base64url');
      this.newProfile(uid);
      this.db.prepare('INSERT INTO sessions VALUES (?,?)').run(this.digest(token), uid);
      return { access_token: token, sub: uid };
    });
  }
  private digest(token: string) { return createHash('sha256').update(token).digest('hex'); }
  guest(token: string) {
    return this.db.prepare('SELECT uid FROM sessions WHERE digest=?').get(this.digest(token))?.uid as string | undefined;
  }
  protected findProfile(uid: string): Profile | undefined {
    const p = this.db.prepare('SELECT nickname,avatar,joinedAt FROM profiles WHERE uid=?').get(uid);
    if (!p) return;
    return { uid, nickname: String(p.nickname), avatar: Number(p.avatar),
      ...(p.joinedAt === null ? {} : { joinedAt: Number(p.joinedAt) }) };
  }
  async profile(uid: string): Promise<Profile> {
    const p = this.findProfile(uid);
    if (!p) throw new Error('游客资料不存在');
    return p;
  }
  async saveProfile(profile: Profile) {
    atomic(this.db, () => this.putProfile(profile));
  }

  saveRoom(g: Game) { atomic(this.db, () => writeRoom(this.db, g)); }
  claimClipStart(roomId: string, position: number, startMs: number) {
    return this.db.prepare(`UPDATE room_clip_starts SET startMs=coalesce(startMs,?)
      WHERE roomId=? AND position=? RETURNING startMs`).get(startMs, roomId, position)?.startMs as number | undefined;
  }
  playlistLastPlayed(uid: string, entry: CatalogEntry) {
    // A room stores its whole queue up front. On early exit, count only questions that reached playback.
    const rows = this.db.prepare(`SELECT q.trackId, MAX(r.changedAt) AS lastPlayed
      FROM room_players p JOIN rooms r ON r.id=p.roomId
      JOIN user_catalog_entries e ON e.entryKey=r.entryKey JOIN room_questions q ON q.roomId=r.id
      WHERE p.uid=? AND e.source=? AND e.storefront=? AND e.kind='playlist' AND e.id=?
        AND (r.phase='finished' OR (r.phase='aborted' AND
          (q.position<r.qIndex OR (q.position=r.qIndex AND r.startsAt>0 AND r.changedAt>=r.startsAt))))
      GROUP BY q.trackId`).all(uid, entry.source, entry.storefront, entry.id);
    return new Map(rows.map(r => [String(r.trackId), Number(r.lastPlayed)]));
  }
  restoreRooms(now: number): Game[] {
    return this.db.prepare(`SELECT * FROM rooms WHERE phase NOT IN ('finished','aborted') OR changedAt>=?
      OR (phase='finished' AND persisted=0)`).all(now - 3600000).map(row => readRoom(this.db, row));
  }
  popularArtists(): CatalogEntry[] {
    const rows = this.db.prepare(`SELECT p.entryKey, COUNT(*) AS plays, MAX(p.finishedAt) AS latest
      FROM artist_plays p JOIN user_catalog_entries e USING(entryKey)
      GROUP BY e.id ORDER BY plays DESC, latest DESC, e.id LIMIT 3`).all();
    return rows.map(r => readEntry(this.db, r.entryKey));
  }
  private keepBest(board: string, score: Score, resultId: number) {
    const current = this.db.prepare(`SELECT r.score,r.elapsed,r.finishedAt FROM leaderboard l
      JOIN score_results r USING(resultId) WHERE l.board=? AND l.uid=?`).get(board, score.uid);
    if (!current || compare(score, { uid: score.uid, score: Number(current.score),
        elapsed: Number(current.elapsed), finishedAt: Number(current.finishedAt) }) < 0) {
      this.db.prepare('INSERT OR REPLACE INTO leaderboard VALUES (?,?,?)').run(board, score.uid, resultId);
    }
  }
  standing(gameId: string, uid: string): RunStanding | undefined {
    const row = this.db.prepare('SELECT previousScore,previousRank,rank,personalBest,opponents,beaten FROM run_standings WHERE gameId=? AND uid=?').get(gameId, uid);
    return row && { previousScore: row.previousScore as number | null, previousRank: row.previousRank as number | null,
      rank: Number(row.rank), personalBest: Boolean(row.personalBest), opponents: Number(row.opponents), beaten: Number(row.beaten) };
  }
  async saveScores(scores: Score[], entry?: CatalogEntry) {
    const db = this.db;
    atomic(db, () => {
      if (entry?.kind === 'artist' && scores.length) {
        const { gameId, finishedAt } = scores[0];
        const key = 'room:' + gameId;
        if (!db.prepare('SELECT 1 FROM user_catalog_entries WHERE entryKey=?').get(key)) writeEntry(db, key, entry);
        db.prepare('INSERT OR REPLACE INTO artist_plays VALUES (?,?,?)').run(gameId, key, finishedAt);
      }
      // Compare against the board before and after the entire room is written.
      const position = db.prepare(`WITH ranked AS (SELECT r.gameId,r.uid,r.score,
        row_number() OVER (ORDER BY r.score DESC,r.elapsed,r.finishedAt,r.uid) AS rank,
        count(*) OVER ()-1 AS opponents,
        sum(CASE WHEN r.uid<>? AND r.score<? THEN 1 ELSE 0 END) OVER () AS beaten
        FROM leaderboard l JOIN score_results r USING(resultId) WHERE l.board=?)
        SELECT * FROM ranked WHERE uid=?`);
      const attempts = scores.filter(s => s.scope.includes(':') && rankedScopes(s).includes(s.scope)).map(score => {
        const board = `${score.rules ?? 'classic-v2'}:${score.scope}:all`;
        const args = [score.uid, score.score, board, score.uid];
        return { score, args, before: position.get(...args) };
      });
      for (const score of scores) {
        const resultId = this.resultId(score);
        db.prepare('INSERT OR REPLACE INTO games VALUES (?,?,?)').run(score.gameId, score.uid, resultId);
        for (const period of periods(score.finishedAt)) for (const scope of rankedScopes(score)) {
          const board = `${score.rules ?? 'classic-v2'}:${scope}:${period}`;
          this.keepBest(board, score, Number(resultId));
        }
        db.prepare(`DELETE FROM score_results WHERE gameId=? AND uid=? AND
          NOT EXISTS (SELECT 1 FROM games WHERE games.resultId=score_results.resultId) AND
          NOT EXISTS (SELECT 1 FROM leaderboard WHERE leaderboard.resultId=score_results.resultId)`).run(score.gameId, score.uid);
      }
      for (const { score, args, before } of attempts) {
        const after = position.get(...args)!;
        db.prepare('INSERT OR IGNORE INTO run_standings VALUES (?,?,?,?,?,?,?,?)')
          .run(score.gameId, score.uid, before?.score ?? null, before?.rank ?? null,
            after.rank, Number(after.gameId === score.gameId), after.opponents, after.beaten);
      }
    });
  }
  async board(board: string, uid: string, offset = 0, limit = 50) {
    const [rules, category, ...parts] = board.split(':');
    const aggregate = ['artist', 'album', 'playlist'].includes(category);
    const condition = aggregate ? 'GLOB' : '=';
    const pattern = aggregate ? rules + ':*:*:' + category + ':*:' + parts.join(':') : board;
    const rows = this.db.prepare(`WITH candidates AS (
      SELECT l.board,r.*,row_number() OVER(PARTITION BY l.uid ORDER BY r.score DESC,r.elapsed,r.finishedAt,l.board) AS personal
      FROM leaderboard l JOIN score_results r USING(resultId) WHERE l.board ${condition} ?
    ), ranked AS (
      SELECT *,row_number() OVER(ORDER BY score DESC,elapsed,finishedAt,uid) AS rank, count(*) OVER () AS total FROM candidates WHERE personal=1
    ) SELECT ranked.*,p.nickname AS currentName,p.avatar AS currentAvatar,p.joinedAt AS currentJoined
      FROM ranked LEFT JOIN profiles p USING(uid) WHERE (rank>? AND rank<=?) OR ranked.uid=? ORDER BY rank`)
      .all(pattern, offset, offset + limit, uid);
    const ranked = rows.map(({ board: name, personal, rank, total, currentName, currentAvatar, currentJoined, ...row }) => ({
      ...readResult(this.db, row),
      ...(currentName !== null ? { nickname: String(currentName), avatar: Number(currentAvatar) } : {}),
      ...(currentJoined !== null ? { joinedAt: Number(currentJoined) } : {}), board: String(name), rank: Number(rank),
    }));
    const total = rows[0]?.total ?? (offset > 0
      ? this.db.prepare(`SELECT count(DISTINCT uid) AS total FROM leaderboard WHERE board ${condition} ?`).get(pattern)?.total
      : 0);
    return { total: Number(total), entries: ranked.filter(r => r.rank > offset && r.rank <= offset + limit), mine: ranked.find(r => r.uid === uid) ?? null };
  }
}

function isLegacyFile(path: string) {
  if (/\.json$/i.test(path)) return true;
  if (path === ':memory:' || !existsSync(path)) return false;
  const fd = openSync(path, 'r');
  try {
    const header = Buffer.alloc(64);
    readSync(fd, header, 0, header.length, 0);
    return header.toString('utf8').trimStart().startsWith('{');
  } finally { closeSync(fd); }
}

export class LocalStore extends SqliteStore {
  private legacyPath?: string;
  constructor(path: string, legacyJsonPath?: string) {
    const legacy = legacyJsonPath ?? (isLegacyFile(path) ? path : undefined);
    const target = legacy && resolve(legacy) === resolve(path)
      ? (/\.json$/i.test(path) ? path.slice(0, -5) : path) + '.sqlite' : path;
    super(target);
    this.legacyPath = legacy;
  }
  async load() {
    if (this.legacyPath) this.importLocalFile(this.legacyPath);
  }
  override async profile(uid: string): Promise<Profile> {
    return this.findProfile(uid) ?? atomic(this.db, () => this.newProfile(uid));
  }
}
