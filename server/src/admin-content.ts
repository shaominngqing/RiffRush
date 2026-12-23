import { randomUUID } from 'node:crypto';
import type { DatabaseSync } from 'node:sqlite';
import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { DiscoveryCatalog } from './discovery.js';
import { itunesSelection, simplified, storefrontCode, type MusicCatalog } from './catalog.js';
import { atomic } from './sqlite-store.js';
import { GameError } from './game.js';

const title = z.string().trim().min(1).max(100);
const position = z.number().int().min(0).max(999999);
const httpsArt = z.union([z.literal(''), z.url({ protocol: /^https$/ }).max(1800)]);
const artwork = z.union([httpsArt, z.string().regex(/^asset:assets\/(theme_art|playlist_art)\/[a-z0-9-]+\.webp$/)]);
const recording = z.object({ storefront: storefrontCode, id: z.string().regex(/^\d+$/) });
const themeFields = z.object({
  title,
  description: z.string().trim().max(500),
  position,
  listed: z.boolean(),
  artwork: artwork.optional(),
  categories: z.array(z.string()).max(100).optional(),
  tracks: z.array(recording).max(1000).optional(),
});
const settings = z.object({
  homeBadge: title,
  homeTitle: title,
  homeSubtitle: z.string().trim().max(250),
  homeArtwork: httpsArt,
  searchHint: title,
  defaultTab: z.enum(['playlists', 'artists', 'albums']),
  artistRegion: storefrontCode,
  chineseMarket: storefrontCode,
  otherMarket: storefrontCode,
  defaultMode: z.enum(['classic', 'snippet']),
  clipSeconds: z.number().int().min(1).max(10),
  boardScope: z.enum(['global', 'artist', 'album', 'playlist']),
  boardPeriod: z.enum(['all', 'week', 'day']),
  searchGroupLimit: z.number().int().min(1).max(40),
  searchResultLimit: z.number().int().min(1).max(40),
});
const picks = z.enum(['artist', 'album']);
const selection = itunesSelection.extend({ kind: picks });
type PickKind = z.infer<typeof picks>;
type ItemParams = { Params: { id: string } };
const notFound = (what: string) => new GameError('找不到' + what, 404);
function distinct(keys: string[], field: string) {
  if (new Set(keys).size !== keys.length) throw new GameError(field + '不能重复');
}
export function clientConfig(db: DatabaseSync, published: boolean) {
  const fields = JSON.parse(
    String(db.prepare('SELECT settings FROM client_content_settings WHERE id=1').get()!.settings),
  ) as z.infer<typeof settings>;
  const slots = db
    .prepare(
      `SELECT slot,theme_id FROM client_playlist_slots JOIN discovery_themes ON id=theme_id
    WHERE (?=0 OR listed=1) ORDER BY client_playlist_slots.position`,
    )
    .all(Number(published));
  return {
    version: 1,
    siteIcpNumber: process.env.SITE_ICP_NUMBER?.trim() || undefined,
    settings: fields,
    placements: {
      home: slots.filter((r) => r.slot === 'home').map((r) => String(r.theme_id)),
      search: slots.filter((r) => r.slot === 'search').map((r) => String(r.theme_id)),
    },
  };
}

export function registerContentEditor(api: FastifyInstance, db: DatabaseSync, catalog: MusicCatalog) {
  const discovery = new DiscoveryCatalog(db);
  const regions = () => db.prepare('SELECT code,name,position FROM discovery_regions ORDER BY position,code').all();
  const categories = () => db.prepare('SELECT id,title,position FROM discovery_audiences ORDER BY position,id').all();
  const tracksOf = (id: string) =>
    db
      .prepare('SELECT storefront,track_id AS id FROM discovery_theme_tracks WHERE theme_id=? ORDER BY position')
      .all(id);
  const regionExists = (code: string) => {
    if (!db.prepare('SELECT 1 FROM discovery_regions WHERE code=?').get(code))
      throw new GameError('请先在地区目录中添加该地区');
  };
  api.get('/editor/options', async () => ({
    regions: regions(),
    categories: categories(),
    themes: db.prepare('SELECT id,title,listed FROM discovery_themes ORDER BY listed DESC,position,id').all(),
    covers: db
      .prepare("SELECT DISTINCT artwork FROM discovery_themes WHERE artwork LIKE 'asset:%' ORDER BY artwork")
      .all()
      .map((r) => r.artwork),
  }));
  api.get('/recordings', async () => ({
    rows: db
      .prepare('SELECT storefront,id,title,credit AS artist FROM discovery_tracks ORDER BY title,credit,storefront,id')
      .all(),
  }));
  api.post('/recordings/import', async (req) => {
    const item = selection.parse(req.body);
    const { tracks } = await catalog.tracks(item);
    if (!tracks.length) throw new GameError('所选专场没有可导入的试听曲目');
    atomic(db, () => {
      const insert =
        db.prepare(`INSERT INTO discovery_tracks(storefront,id,title,credit,artwork,preview_url) VALUES(?,?,?,?,?,?)
        ON CONFLICT(storefront,id) DO NOTHING`);
      for (const t of tracks) insert.run(item.storefront, t.id, t.title, t.artist, t.artwork, t.previewUrl);
    });
    return { tracks: tracks.map((t) => ({ storefront: item.storefront, id: t.id, title: t.title, artist: t.artist })) };
  });
  api.get<ItemParams>('/themes/:id', async (req) => {
    const id = req.params.id;
    const theme = db
      .prepare(
        'SELECT id,title,description,artwork,position,listed,storefront,selection_mode AS source FROM discovery_themes WHERE id=?',
      )
      .get(id);
    if (!theme) throw notFound('这张歌单');
    return {
      ...theme,
      categories: db
        .prepare('SELECT audience_id FROM discovery_theme_audiences WHERE theme_id=?')
        .all(id)
        .map((r) => r.audience_id),
      tracks: tracksOf(id),
    };
  });
  function saveTheme(id: string, b: z.infer<typeof themeFields>, newRegion?: string) {
    return atomic(db, () => {
      if (newRegion) {
        regionExists(newRegion);
        db.prepare(
          `INSERT INTO discovery_themes(id,title,description,position,listed,artwork,storefront,genre_id,track_count,updated_at,checked_at,selection_mode)
          VALUES(?,?,?,?,?,?,?,0,0,'',0,'curated')`,
        ).run(id, b.title, b.description, b.position, Number(b.listed), b.artwork ?? '', newRegion);
      }
      const old = db.prepare('SELECT listed,selection_mode AS source FROM discovery_themes WHERE id=?').get(id);
      if (!old) throw notFound('这张歌单');
      db.prepare(
        'UPDATE discovery_themes SET title=?,description=?,position=?,listed=?,artwork=coalesce(?,artwork) WHERE id=?',
      ).run(b.title, b.description, b.position, Number(b.listed), b.artwork ?? null, id);
      if (b.categories) {
        distinct(b.categories, '歌单分类');
        const valid = new Set(categories().map((r) => r.id));
        if (b.categories.some((k) => !valid.has(k))) throw new GameError('所选分类已移除，请重新选择');
        db.prepare('DELETE FROM discovery_theme_audiences WHERE theme_id=?').run(id);
        const insert = db.prepare('INSERT INTO discovery_theme_audiences VALUES(?,?)');
        for (const key of b.categories) insert.run(id, key);
      }
      if (b.tracks) {
        if (old.source !== 'curated') throw new GameError('榜单曲目由音乐来源更新');
        distinct(
          b.tracks.map((t) => t.storefront + ':' + t.id),
          '曲目',
        );
        const find = db.prepare('SELECT credit FROM discovery_tracks WHERE storefront=? AND id=?');
        const credits = new Set<string>();
        db.prepare('DELETE FROM discovery_theme_tracks WHERE theme_id=?').run(id);
        const insert = db.prepare(
          'INSERT INTO discovery_theme_tracks(theme_id,position,storefront,track_id) VALUES(?,?,?,?)',
        );
        b.tracks.forEach((t, i) => {
          const row = find.get(t.storefront, t.id);
          if (!row) throw new GameError('所选录音已不存在');
          insert.run(id, i, t.storefront, t.id);
          credits.add(String(row.credit));
        });
        db.prepare('DELETE FROM discovery_theme_credits WHERE theme_id=?').run(id);
        db.prepare('DELETE FROM discovery_theme_artists WHERE theme_id=?').run(id);
        const credit = db.prepare('INSERT INTO discovery_theme_credits VALUES(?,?,?)');
        [...credits].forEach((name, i) => credit.run(id, i, name));
        db.prepare('DELETE FROM discovery_theme_counts WHERE theme_id=?').run(id);
        db.prepare('UPDATE discovery_themes SET track_count=?,updated_at=? WHERE id=?').run(
          b.tracks.length,
          new Date().toISOString(),
          id,
        );
      }
      if (b.listed && old.source === 'curated' && (newRegion || !old.listed || b.tracks)) {
        const { tracks } = discovery.curatedRecordings(id, process.env.PLAYLIST_PERSONAL_PLAYBACK === '1');
        if (tracks.length < 4) throw new GameError('上架需要至少 4 首可出题的不同歌曲；可以先保存为未上架歌单');
      }
      return { id, saved: true };
    });
  }
  api.post('/themes', async (req) => {
    const b = themeFields.extend({ storefront: storefrontCode }).parse(req.body);
    return saveTheme('mix-' + randomUUID(), b, b.storefront);
  });
  api.put<ItemParams>('/themes/:id', async (req) => saveTheme(req.params.id, themeFields.parse(req.body)));
  api.delete<ItemParams>('/themes/:id', async (req) => {
    if (!db.prepare('DELETE FROM discovery_themes WHERE id=?').run(req.params.id).changes) throw notFound('这张歌单');
    return { deleted: true };
  });
  const categoryFields = z.object({ title, position });
  function saveCategory(id: string, b: z.infer<typeof categoryFields>, create: boolean) {
    if (db.prepare('SELECT 1 FROM discovery_audiences WHERE title=? AND id<>?').get(b.title, id))
      throw new GameError('分类名称已存在');
    if (create)
      db.prepare('INSERT INTO discovery_audiences(id,title,position) VALUES(?,?,?)').run(id, b.title, b.position);
    else if (
      !db.prepare('UPDATE discovery_audiences SET title=?,position=? WHERE id=?').run(b.title, b.position, id).changes
    )
      throw notFound('这个分类');
    return { id };
  }
  api.post('/categories', async (req) => saveCategory(randomUUID(), categoryFields.parse(req.body), true));
  api.put<ItemParams>('/categories/:id', async (req) =>
    saveCategory(req.params.id, categoryFields.parse(req.body), false),
  );
  api.delete<ItemParams>('/categories/:id', async (req) => {
    if (!db.prepare('DELETE FROM discovery_audiences WHERE id=?').run(req.params.id).changes)
      throw notFound('这个分类');
    return { deleted: true };
  });
  api.put('/regions', async (req) => {
    const b = z.object({ code: storefrontCode, name: title, position }).parse(req.body);
    db.prepare(
      `INSERT INTO discovery_regions(code,name,position,updated_at,checked_at) VALUES(?,?,?,'',0)
      ON CONFLICT(code) DO UPDATE SET name=excluded.name,position=excluded.position`,
    ).run(b.code, b.name, b.position);
    return { saved: true };
  });
  api.get('/nickname-terms', async () => ({
    rows: db.prepare('SELECT kind,term FROM nickname_terms ORDER BY kind,term').all(),
  }));
  api.put('/nickname-terms/:kind', async (req) => {
    const { kind } = z.object({ kind: z.enum(['theme', 'music', 'place']) }).parse(req.params);
    const { terms } = z
      .object({
        terms: z
          .array(
            z
              .string()
              .normalize('NFKC')
              .trim()
              .min(1)
              .max(4)
              .regex(/^[^\p{C}\p{Zl}\p{Zp}]+$/u),
          )
          .max(200),
      })
      .parse(req.body);
    if (kind !== 'place' && !terms.length) throw new GameError('请至少保留一个词');
    distinct(terms, '昵称词条');
    atomic(db, () => {
      db.prepare('DELETE FROM nickname_terms WHERE kind=?').run(kind);
      const insert = db.prepare('INSERT INTO nickname_terms(kind,term) VALUES(?,?)');
      terms.forEach((t) => insert.run(kind, t));
    });
    return { saved: true };
  });
  api.get('/client-config', async () => clientConfig(db, false));
  api.put('/client-config', async (req) => {
    const ids = z.array(z.string()).max(50);
    const b = z.object({ settings, placements: z.object({ home: ids, search: ids }) }).parse(req.body);
    regionExists(b.settings.artistRegion);
    atomic(db, () => {
      db.prepare('UPDATE client_content_settings SET settings=? WHERE id=1').run(JSON.stringify(b.settings));
      db.prepare('DELETE FROM client_playlist_slots').run();
      const insert = db.prepare('INSERT INTO client_playlist_slots VALUES(?,?,?)');
      const exists = db.prepare('SELECT 1 FROM discovery_themes WHERE id=?');
      for (const [slot, items] of Object.entries(b.placements)) {
        distinct(items, '推荐歌单');
        items.forEach((id, i) => {
          if (!exists.get(id)) throw new GameError('推荐歌单已被删除，请刷新');
          insert.run(slot, i, id);
        });
      }
    });
    return { saved: true };
  });
  function featured(kind: PickKind) {
    if (kind === 'artist')
      return db
        .prepare(
          `SELECT a.id,a.name AS title,a.artwork,coalesce(e.storefront,'CN') AS storefront,
      e.playable_count AS playableCount FROM discovery_featured_artists f JOIN discovery_artists a ON a.id=f.artist_id
      LEFT JOIN discovery_artist_quiz_editions e ON e.artist_id=a.id ORDER BY f.position`,
        )
        .all();
    return db
      .prepare(
        `SELECT a.id,a.title,a.artist AS subtitle,a.artwork,a.storefront,f.playable_count AS playableCount
      FROM discovery_classic_albums f JOIN discovery_albums a ON (a.storefront,a.id)=(f.storefront,f.album_id) ORDER BY f.position`,
      )
      .all();
  }
  const pickParams = z.object({ kind: picks });
  api.get('/picks/:kind', async (req) => ({
    rows: featured(pickParams.parse(req.params).kind).map((r) => ({ ...r, title: simplified(String(r.title)) })),
  }));
  api.get('/pick-search', async (req) => {
    const { kind, q, storefront, online } = z
      .object({ kind: picks, q: z.string().trim().max(100), storefront: storefrontCode, online: z.enum(['0', '1']) })
      .parse(req.query);
    if (online === '1') {
      if (!q) return { rows: [] };
      return { rows: await catalog.search(q, kind, storefront) };
    }
    const rows =
      kind === 'artist'
        ? db
            .prepare(
              `SELECT a.id,a.name AS title,a.artwork,? AS storefront
      FROM discovery_artists a
      WHERE a.name IS NOT NULL ORDER BY a.name`,
            )
            .all(storefront)
        : db
            .prepare(
              `SELECT id,title,artist AS subtitle,artwork,storefront FROM discovery_albums
        WHERE storefront=? ORDER BY title,id`,
            )
            .all(storefront);
    const search = simplified(q.normalize('NFKC')).toLowerCase();
    return {
      rows: rows
        .filter(
          (r) =>
            r.id === q ||
            simplified(String(r.title) + ' ' + String(r.subtitle ?? ''))
              .toLowerCase()
              .includes(search),
        )
        .slice(0, 50)
        .map((r) => ({ ...r, title: simplified(String(r.title)) })),
    };
  });
  api.post('/picks/:kind', async (req) => {
    const { kind } = pickParams.parse(req.params);
    const { id, storefront } = recording.parse(req.body);
    regionExists(storefront);
    const existing = () =>
      featured(kind).some((r) => r.id === id && (kind === 'artist' || r.storefront === storefront));
    if (existing()) throw new GameError('已经在推荐名单中', 409);
    const known =
      kind === 'artist'
        ? db
            .prepare('SELECT 1 FROM discovery_artist_quiz_editions WHERE artist_id=? AND storefront=?')
            .get(id, storefront)
        : db
            .prepare('SELECT playable_count FROM discovery_album_quiz_editions WHERE album_id=? AND storefront=?')
            .get(id, storefront);
    const detail = known ? null : await catalog.tracks({ source: 'itunes', kind, id, storefront });
    if (detail && (!detail.entry.title || detail.tracks.length < (kind === 'artist' ? 10 : 4)))
      throw new GameError('该地区的可出题歌曲不足，请换一个专场或地区');
    const now = new Date().toISOString();
    atomic(db, () => {
      if (existing()) throw new GameError('已经在推荐名单中', 409);
      if (kind === 'artist') {
        if (detail) {
          db.prepare(
            `INSERT INTO discovery_artists(id,name,artwork) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET
            name=coalesce(discovery_artists.name,excluded.name),artwork=coalesce(discovery_artists.artwork,excluded.artwork)`,
          ).run(id, detail.entry.title, detail.entry.artwork ?? null);
          db.prepare('INSERT OR REPLACE INTO discovery_artist_quiz_editions VALUES(?,?,?,?)').run(
            id,
            storefront,
            detail.tracks.length,
            now,
          );
        }
        db.prepare(
          'INSERT INTO discovery_featured_artists SELECT ?,coalesce(max(position),0)+1 FROM discovery_featured_artists',
        ).run(id);
      } else {
        if (detail) {
          const { entry, tracks } = detail;
          db.prepare(
            `INSERT INTO discovery_albums(storefront,id,title,artist,artwork,track_count) VALUES(?,?,?,?,?,?)
          ON CONFLICT(storefront,id) DO UPDATE SET title=excluded.title,artist=excluded.artist,artwork=excluded.artwork,track_count=excluded.track_count`,
          ).run(storefront, id, entry.title, entry.subtitle, entry.artwork ?? '', entry.trackCount ?? tracks.length);
          db.prepare('INSERT OR REPLACE INTO discovery_album_quiz_editions VALUES(?,?,?)').run(
            storefront,
            id,
            tracks.length,
          );
        }
        db.prepare(
          'INSERT INTO discovery_classic_albums SELECT ?,?,coalesce(max(position),0)+1,? FROM discovery_classic_albums',
        ).run(storefront, id, detail?.tracks.length ?? known!.playable_count);
        db.prepare("UPDATE discovery_quiz_collections SET verified_at=? WHERE id='classic-albums'").run(now);
      }
    });
    return { saved: true };
  });
  api.put('/picks/:kind', async (req) => {
    const { kind } = pickParams.parse(req.params);
    const b = recording
      .extend({
        rank: z.number().int().positive(),
        title,
        subtitle: z.string().trim().max(150).default(''),
        artwork: httpsArt,
      })
      .parse(req.body);
    atomic(db, () => {
      const rows = featured(kind);
      const index = rows.findIndex((r) => r.id === b.id && r.storefront === b.storefront);
      if (index < 0) throw notFound('这条推荐');
      if (kind === 'artist')
        db.prepare('UPDATE discovery_artists SET name=?,artwork=? WHERE id=?').run(b.title, b.artwork || null, b.id);
      else
        db.prepare('UPDATE discovery_albums SET title=?,artist=?,artwork=? WHERE id=? AND storefront=?').run(
          b.title,
          b.subtitle,
          b.artwork,
          b.id,
          b.storefront,
        );
      const [item] = rows.splice(index, 1);
      rows.splice(Math.min(b.rank - 1, rows.length), 0, item);
      if (kind === 'artist') {
        db.prepare('DELETE FROM discovery_featured_artists').run();
        const insert = db.prepare('INSERT INTO discovery_featured_artists VALUES(?,?)');
        rows.forEach((r, i) => insert.run(r.id, i + 1));
      } else {
        db.prepare('DELETE FROM discovery_classic_albums').run();
        const insert = db.prepare('INSERT INTO discovery_classic_albums VALUES(?,?,?,?)');
        rows.forEach((r, i) => insert.run(r.storefront, r.id, i + 1, r.playableCount));
        db.prepare("UPDATE discovery_quiz_collections SET verified_at=? WHERE id='classic-albums'").run(
          new Date().toISOString(),
        );
      }
    });
    return { saved: true };
  });
  api.delete('/picks/:kind', async (req) => {
    const { kind } = pickParams.parse(req.params),
      { id, storefront } = recording.parse(req.query);
    atomic(db, () => {
      const result =
        kind === 'artist'
          ? db.prepare('DELETE FROM discovery_featured_artists WHERE artist_id=?').run(id)
          : db.prepare('DELETE FROM discovery_classic_albums WHERE album_id=? AND storefront=?').run(id, storefront);
      if (!result.changes) throw notFound('这条推荐');
      if (kind === 'album')
        db.prepare("UPDATE discovery_quiz_collections SET verified_at=? WHERE id='classic-albums'").run(
          new Date().toISOString(),
        );
    });
    return { deleted: true };
  });
}
