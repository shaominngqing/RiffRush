import { readdirSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import type { DatabaseSync } from 'node:sqlite';
import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { MusicCatalog } from './catalog.js';
import { registerContentEditor } from './admin-content.js';
import { adminAuth } from './admin-auth.js';
import { atomic } from './sqlite-store.js';
import { avatarCount, type Profile } from './store-types.js';
import { GameError } from './game.js';

export const profileFields = z.object({
  nickname: z
    .string()
    .normalize('NFKC')
    .trim()
    .min(1)
    .max(16)
    .regex(/^[^\p{C}\p{Zl}\p{Zp}]+$/u),
  avatar: z.number().int().min(0).lt(avatarCount),
});
const listQuery = z.object({
  q: z.string().trim().max(100).default(''),
  page: z.coerce.number().int().min(1).max(1000000).default(1),
});
const phase = z.enum(['all', 'active', 'finished', 'aborted']).default('all');
const roomColumns = `SELECT r.id,e.title,e.artwork,r.mode,r.phase,r.createdAt,r.changedAt,r.code IS NOT NULL AS multiplayer,
  (SELECT count(*) FROM room_players p WHERE p.roomId=r.id) AS players
  FROM rooms r JOIN user_catalog_entries e USING(entryKey)`;
const kind = z.enum(['all', 'artist', 'album', 'playlist']);
const pageSize = 15;
const day = 86400000,
  offset = 8 * 3600000;

export async function registerAdmin(
  root: FastifyInstance,
  db: DatabaseSync,
  updateProfile: (uid: string, body: z.infer<typeof profileFields>) => Promise<Profile>,
  catalog: MusicCatalog,
  onSetup?: (token: string) => void,
) {
  root.get('/admin', async (_, reply) => reply.redirect('admin/'));
  await root.register(
    async (panel) => {
      panel.addHook('onRequest', async (_, reply) => {
        reply
          .header('Cache-Control', 'no-store')
          .header('X-Content-Type-Options', 'nosniff')
          .header('Referrer-Policy', 'no-referrer')
          .header('X-Frame-Options', 'DENY');
      });
      const assets = new URL('../admin/', import.meta.url);
      panel.get('/', { prefixTrailingSlash: 'slash' }, async (_, reply) =>
        reply
          .type('text/html')
          .header(
            'Content-Security-Policy',
            "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' https:; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
          )
          .send(await readFile(new URL('index.html', assets))),
      );
      const types: Record<string, string> = {
        js: 'text/javascript',
        css: 'text/css',
        svg: 'image/svg+xml',
        ttf: 'font/ttf',
        webp: 'image/webp',
      };
      const files = [
        'admin.js',
        'icons.js',
        'content.js',
        'admin.css',
        'mark.svg',
        'brand.ttf',
        'avatars.webp',
        ...readdirSync(new URL('covers/', assets))
          .filter((f) => f.endsWith('.webp'))
          .map((f) => 'covers/' + f),
      ];
      for (const file of files)
        panel.get('/' + file, async (_, reply) =>
          reply
            .type(types[file.split('.').pop()!])
            .header(
              'Cache-Control',
              file.endsWith('.js') || file.endsWith('.css') ? 'no-cache' : 'public, max-age=86400',
            )
            .send(await readFile(new URL(file, assets))),
        );

      const requireAdmin = adminAuth(panel, db, onSetup);
      await panel.register(
        async (api) => {
          api.addHook('onRequest', async (req) => requireAdmin(req));
          registerContentEditor(api, db, catalog);
          api.get('/overview', async (req) => {
            const { days } = z.object({ days: z.enum(['7', '30']).default('7') }).parse(req.query);
            const now = Date.now(),
              today = Math.floor((now + offset) / day) * day - offset;
            const start = today - (Number(days) - 1) * day;
            const daily = db
              .prepare(
                `SELECT CAST((createdAt-?)/86400000 AS INTEGER) AS i, count(DISTINCT r.id) AS games,
          count(DISTINCT p.uid) AS players FROM rooms r LEFT JOIN room_players p ON p.roomId=r.id
          WHERE createdAt>=? GROUP BY i`,
              )
              .all(start, start);
            return {
              now,
              stats: db
                .prepare(
                  `SELECT (SELECT count(*) FROM profiles) users,(SELECT count(*) FROM rooms) games,
            (SELECT count(*) FROM rooms WHERE phase NOT IN ('finished','aborted')) active,
            (SELECT count(*) FROM discovery_themes WHERE listed=1) listed`,
                )
                .get(),
              trend: Array.from({ length: Number(days) }, (_, i) => {
                const row = daily.find((r) => r.i === i);
                return {
                  date: new Date(start + i * day + offset).toISOString().slice(0, 10),
                  games: row?.games ?? 0,
                  players: row?.players ?? 0,
                };
              }),
              featured:
                db
                  .prepare(
                    'SELECT id,title,artwork,track_count AS tracks FROM discovery_themes WHERE listed=1 ORDER BY position,id LIMIT 1',
                  )
                  .get() ?? null,
              recent: db.prepare(roomColumns + ' ORDER BY r.changedAt DESC,r.id LIMIT 5').all(),
            };
          });
          api.get('/users', async (req) => {
            const { q, page } = listQuery.parse(req.query);
            const where = ' FROM profiles p WHERE instr(lower(nickname),lower(?)) OR instr(lower(uid),lower(?))';
            return {
              total: db.prepare('SELECT count(*) AS n' + where).get(q, q)!.n,
              pageSize,
              rows: db
                .prepare(
                  `SELECT uid,nickname,avatar,joinedAt,
            (SELECT count(*) FROM games g WHERE g.uid=p.uid) AS finished` +
                    where +
                    ' ORDER BY joinedAt DESC,uid LIMIT ? OFFSET ?',
                )
                .all(q, q, pageSize, (page - 1) * pageSize),
            };
          });
          api.get<{ Params: { id: string } }>('/users/:id', async (req) => {
            const { id } = req.params;
            const profile = db.prepare('SELECT uid,nickname,avatar,joinedAt FROM profiles WHERE uid=?').get(id);
            if (!profile) throw new GameError('找不到这位玩家', 404);
            return {
              profile,
              stats: db
                .prepare(
                  `SELECT count(*) AS finished, max(score) AS best,
          (SELECT count(*) FROM playlist_imports WHERE uid=?) AS imports FROM games g JOIN score_results r USING(resultId) WHERE g.uid=?`,
                )
                .get(id, id),
              recent: db
                .prepare(
                  `SELECT r.gameId,r.setTitle,r.score,r.correct,r.questions,r.finishedAt FROM games g JOIN score_results r USING(resultId)
            WHERE g.uid=? ORDER BY r.finishedAt DESC LIMIT 5`,
                )
                .all(id),
            };
          });
          api.put<{ Params: { id: string } }>('/users/:id', async (req) => {
            if (!db.prepare('SELECT 1 FROM profiles WHERE uid=?').get(req.params.id))
              throw new GameError('找不到这位玩家', 404);
            return updateProfile(req.params.id, profileFields.parse(req.body));
          });
          api.get('/rooms', async (req) => {
            const { q, page, status } = listQuery.extend({ status: phase }).parse(req.query);
            const states: Record<typeof status, string> = {
              all: '1',
              active: "r.phase NOT IN ('finished','aborted')",
              finished: "r.phase='finished'",
              aborted: "r.phase='aborted'",
            };
            const where = ' WHERE ' + states[status] + ' AND (instr(lower(e.title),lower(?)) OR instr(r.id,?))';
            return {
              total: db
                .prepare('SELECT count(*) n FROM rooms r JOIN user_catalog_entries e USING(entryKey)' + where)
                .get(q, q)!.n,
              pageSize,
              rows: db
                .prepare(roomColumns + where + ' ORDER BY r.changedAt DESC,r.id LIMIT ? OFFSET ?')
                .all(q, q, pageSize, (page - 1) * pageSize),
            };
          });
          api.get<{ Params: { id: string } }>('/rooms/:id', async (req) => {
            const room = db.prepare(roomColumns + ' WHERE r.id=?').get(req.params.id);
            if (!room) throw new GameError('找不到这场对局', 404);
            return {
              room,
              players: db
                .prepare(
                  `SELECT uid,nickname,avatar,score,correct FROM room_players WHERE roomId=? ORDER BY score DESC,position`,
                )
                .all(req.params.id),
            };
          });
          api.get('/themes', async () => ({
            rows: db
              .prepare(
                `SELECT id,title,description,artwork,position,track_count AS tracks,listed,selection_mode AS source
          FROM discovery_themes ORDER BY listed DESC, position,id`,
              )
              .all(),
          }));
          api.get('/suggestions', async () => ({
            rows: db.prepare('SELECT kind,term FROM search_suggestions ORDER BY kind,position').all(),
          }));
          api.put('/suggestions/:kind', async (req) => {
            const group = z.object({ kind }).parse(req.params).kind;
            const { terms } = z.object({ terms: z.array(z.string().trim().min(1).max(80)).max(50) }).parse(req.body);
            if (new Set(terms).size !== terms.length) throw new GameError('同一分类内的推荐词不能重复');
            atomic(db, () => {
              db.prepare('DELETE FROM search_suggestions WHERE kind=?').run(group);
              const insert = db.prepare('INSERT INTO search_suggestions(kind,term,position) VALUES(?,?,?)');
              terms.forEach((term, i) => insert.run(group, term, i + 1));
            });
            return { saved: true };
          });
        },
        { prefix: '/data' },
      );
    },
    { prefix: '/admin' },
  );
}
