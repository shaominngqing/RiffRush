import type { SqliteStore } from './sqlite-store.js';
import Fastify from 'fastify';
import cors from '@fastify/cors';
import websocket from '@fastify/websocket';
import { z } from 'zod';
import { createHmac, timingSafeEqual } from 'node:crypto';
import { type WebSocket } from 'ws';
import { readImportedTracks } from './import-tracks.js';
import { resolveNeteasePlaylistId } from './netease-playlists.js';
import { DiscoveryCatalog } from './discovery.js';
import { itunesSelection, CatalogError, ITunesCatalog, selectionSchema, storefrontCode, type MusicCatalog, type Selection } from './catalog.js';
import { GameError, Games } from './game.js';
import { NicknameTaken } from './nicknames.js';
import { clientConfig } from './admin-content.js';
import { registerAdmin, profileFields } from './admin.js';
import { rankingDirectory } from './ranking-directory.js';
import { periods } from './store.js';

export type AppConfig = { mode: 'local' | 'self-hosted'; localSecret?: string; origins?: string[]; onAdminSetup?: (token: string) => void };
export async function buildApp(config: AppConfig, store: SqliteStore, providedCatalog?: MusicCatalog) {
  if (config.mode === 'local' && !config.localSecret) throw new Error('LOCAL_AUTH_SECRET is required in local mode');
  const discovery = new DiscoveryCatalog(store.db);
  const catalog = providedCatalog ?? new ITunesCatalog(store.db, discovery);
  const app = Fastify({ logger: { redact: ['req.headers.authorization'] } });
  await app.register(cors, {
    origin: config.origins ?? ['http://localhost:7357', 'http://127.0.0.1:7357'],
    methods: ['GET', 'HEAD', 'POST', 'PUT'],
  });
  await app.register(websocket, { options: { maxPayload: 8192 } });
  const games = new Games({ tracks: playerTracks }, store);
  const peers = new Map<WebSocket, { uid: string; gameId: string }>();
  games.onChange = g => {
    store.saveRoom(g);
    for (const [socket, peer] of peers) {
      if (peer.gameId !== g.id || socket.readyState !== 1) continue;
      if (g.players.some(p => p.uid === peer.uid)) socket.send(JSON.stringify(games.snapshot(g, peer.uid)));
      else socket.close(1000, 'Left room');
    }
  };
  for (const room of store.restoreRooms(Date.now())) {
    if (room.mode === 'snippet' && room.phase === 'playing') room.lastContactAt = Date.now();
    games.games.set(room.id, room);
    if (room.phase === 'finished' && !room.persisted) await games.persist(room);
  }
  const timer = setInterval(() => games.tick(), 200);
  app.addHook('onClose', async () => { clearInterval(timer); for (const socket of peers.keys()) socket.close(); });
  app.setErrorHandler((error, req, reply) => {
    if (error instanceof z.ZodError) return reply.code(400).send({ message: '请求内容不正确' });
    if (error instanceof NicknameTaken) return reply.code(409).send({ message: error.message, suggestions: error.suggestions });
    if (error instanceof CatalogError) return reply.code(422).send({ message: error.message });
    if (error instanceof GameError) return reply.code(error.status).send({ message: error.message });
    req.log.error({ err: error }, 'request failed');
    return reply.code(503).send({ message: '服务暂时不可用，请稍后重试' });
  });
  const sign = (uid: string) => createHmac('sha256', config.localSecret!).update(uid).digest('hex');
  async function authenticate(authorization?: string): Promise<string> {
    const token = authorization?.startsWith('Bearer ') ? authorization.slice(7) : '';
    if (!token) throw new GameError('游客身份已过期，请重新连接', 401);
    if (config.mode === 'local') {
      const [uid, signature] = token.split('.');
      if (!uid || !signature || signature.length !== 64 || !/^[a-f0-9]+$/.test(signature) || !timingSafeEqual(Buffer.from(signature, 'hex'), Buffer.from(sign(uid), 'hex'))) throw new GameError('身份校验失败', 401);
      return uid;
    }
    const uid = store.guest(token);
    if (!uid) throw new GameError('游客凭证无效', 401);
    return uid;
  }
  if (config.mode === 'self-hosted') app.post('/auth/guest', async () => store.issueGuest());
  app.get('/health', async () => ({ ok: true, mode: config.mode, name: 'RiffRush' }));
  app.get('/site/contact', async (request, reply) => {
    await authenticate(request.headers.authorization);
    return reply.header('Cache-Control', 'no-store').send({ email: process.env.SITE_CONTACT_EMAIL?.trim() || null });
  });
  if (config.mode === 'local') app.post('/dev/guest', async request => {
    const { deviceId } = z.object({ deviceId: z.string().regex(/^[a-zA-Z0-9-]{16,80}$/) }).parse(request.body);
    return { access_token: `${deviceId}.${sign(deviceId)}`, sub: deviceId, expires_in: 86400 };
  });
  function savedPlaylists(uid: string) {
    const personal = process.env.PLAYLIST_PERSONAL_PLAYBACK === '1';
    return store.playlists(uid).map(entry => entry.source === 'netease' && Boolean(entry.personalPlayback) !== personal
      ? { ...entry, playableCount: undefined } : entry);
  }
  async function playerTracks(selection: Selection, uid?: string) {
    if (selection.source !== 'netease' || !uid) return catalog.tracks(selection);
    const owned = store.playlists(uid).find(e => e.source === 'netease' && e.id === selection.id);
    if (!owned) return catalog.tracks(selection);
    try {
      const detail = await catalog.tracks(selection);
      if (!detail.notice) store.refreshPlaylist(uid, detail);
      return detail;
    } catch (error) {
      if (!(error instanceof CatalogError) || process.env.PLAYLIST_PERSONAL_PLAYBACK !== '1' || !owned.personalPlayback) throw error;
      const saved = readImportedTracks(store.db, uid, selection.id, true);
      if (!saved?.tracks.length) throw error;
      return { ...saved, entry: { ...owned, playableCount: saved.tracks.length }, notice: '当前使用上次保存的歌单曲目' };
    }
  }
  app.get('/catalog/client-config', async (_, reply) => reply.header('Cache-Control','no-cache').send(clientConfig(store.db, true)));
  app.get('/catalog/playlists', async request => {
    const { category } = z.object({ category: z.string().optional() }).parse(request.query);
    const entries = discovery.themeDirectory();
    const used = new Set(entries.flatMap(e => e.tags ?? []));
    const categories = store.db.prepare('SELECT title FROM discovery_audiences ORDER BY position,id').all()
      .map(r => String(r.title)).filter(title => used.has(title));
    return { entries: category ? entries.filter(e => e.tags?.includes(category)) : entries, categories };
  });
  app.get('/catalog/search/suggestions', async () => ({
    entries: store.db.prepare('SELECT kind, term FROM search_suggestions ORDER BY kind, position').all(),
  }));
  app.get('/catalog/albums/discover', async request => {
    const { collection } = z.object({ storefront: z.literal('CN').optional(), collection: z.enum(['featured','chart']).default('featured') }).parse(request.query);
    return discovery.discoverAlbums(collection);
  });
  app.get('/catalog/artists/discover', async request => {
    const { storefront } = z.object({ storefront: storefrontCode.default('CN') }).parse(request.query);
    return discovery.discoverArtists(storefront);
  });
  app.get('/me/playlists', async request => ({
    entries: savedPlaylists(await authenticate(request.headers.authorization)),
  }));
  app.post('/me/playlists/import', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { text } = z.object({ text: z.string().trim().min(1).max(4096) }).parse(request.body);
    const id = await resolveNeteasePlaylistId(text);
    const detail = await catalog.tracks({ source: 'netease', kind: 'playlist', storefront: 'CN', id });
    return { ...detail, entry: await store.savePlaylist(uid, detail.entry, undefined, detail) };
  });
  app.put('/me/playlists/:id/publication', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { id } = z.object({ id: z.string() }).parse(request.params);
    const { published } = z.object({ published: z.boolean() }).parse(request.body);
    const entry = store.playlists(uid).find(item => item.id === id);
    if (!entry) throw new GameError('请先导入这张歌单', 404);
    if (published) throw new GameError('导入的歌单仅保存在我的歌单，仍可邀请朋友一起玩', 410);
    return { entry: await store.savePlaylist(uid, entry, false) };
  });
  app.get('/catalog/search', async request => {
    const q = z.object({ term: z.string().trim().min(1).max(80), kind: z.enum(['artist', 'song', 'album', 'playlist']).default('artist'), storefront: storefrontCode.default('HK'), artwork: z.enum(['true', 'false']).default('true') }).parse(request.query);
    return { entries: await catalog.search(q.term, q.kind, q.storefront, q.artwork === 'true') };
  });
  app.get('/catalog/artist-image', async (request, reply) => {
    const { id, storefront } = itunesSelection.pick({ id: true, storefront: true }).parse(request.query);
    const portrait = discovery.knownArtistPortrait(id);
    if (portrait) return reply.header('Cache-Control', 'public, max-age=86400').send({ artwork: portrait });
    // Apple Music may redirect an artist request to the storefront homepage.
    for (const region of new Set(['cn', storefront.toLowerCase()])) {
      const page = await fetch(`https://music.apple.com/${region}/artist/${id}`, {
        signal: AbortSignal.timeout(4500),
      }).catch(() => null);
      if (!page?.ok || !new URL(page.url).pathname.endsWith('/' + id)) {
        await page?.body?.cancel();
        continue;
      }
      const html = await page.text();
      const artwork = html.match(/<meta\s+property="og:image"\s+content="(https:\/\/[\w.-]+\.mzstatic\.com\/[^"]+)"/i)?.[1];
      if (artwork && /\/thumb\/(?:AMCArtistImages|Features)/.test(artwork)) {
        // Request the photo itself; Apple's social card puts a small circle on a white canvas.
        const portrait = artwork.replace(/\/1200x630cw\.[a-z0-9]+$/i, '/900x900bb.jpg');
        discovery.saveArtistPortrait(id, portrait);
        return reply.header('Cache-Control', 'public, max-age=86400').send({ artwork: portrait });
      }
    }
    return reply.header('Cache-Control', 'no-store').send({ artwork: null });
  });
  app.post('/catalog/tracks', async request => {
    const selection = selectionSchema.parse(request.body);
    const uid = selection.source === 'netease' && request.headers.authorization
      ? await authenticate(request.headers.authorization) : undefined;
    return playerTracks(selection, uid);
  });
  app.get('/profile', async request => {
    const uid = await authenticate(request.headers.authorization);
    return await store.profile(uid);
  });
  async function updateProfile(uid: string, body: z.infer<typeof profileFields>) {
    await store.saveProfile({ uid, ...body });
    const profile = await store.profile(uid);
    for (const game of games.games.values()) {
      const player = game.players.find(p => p.uid === uid);
      if (player) { Object.assign(player, profile); games.onChange(game); }
    }
    return profile;
  }
  app.put('/profile', async request => updateProfile(await authenticate(request.headers.authorization), profileFields.parse(request.body)));
  await registerAdmin(app, store.db, updateProfile, catalog, config.onAdminSetup);
  app.post('/games', async request => {
    const uid = await authenticate(request.headers.authorization);
    const body = z.object({
      selection: selectionSchema, instantFeedback: z.boolean().default(false), room: z.boolean().default(false),
      autoSwap: z.boolean().default(false), sharedClips: z.boolean().default(false), classicVersion: z.literal(3).optional(),
      mode: z.enum(['classic', 'snippet']).default('classic'), clipSeconds: z.number().int().min(1).max(10).default(3),
    }).parse(request.body);
    const p = await store.profile(uid);
    const g = await games.create(p, body.selection, body.room, body.mode, body.clipSeconds, body.classicVersion ?? 2,
      body.instantFeedback && (body.classicVersion === 3 || body.mode === 'snippet'), body.sharedClips, body.autoSwap);
    return games.snapshot(g, uid);
  });
  app.post('/rooms/join', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { code, supportsSnippet, classicVersion, supportsSharedClips, autoSwap } = z.object({
      code: z.string().regex(/^\d{6}$/), supportsSnippet: z.boolean().default(false),
      classicVersion: z.literal(3).optional(), supportsSharedClips: z.boolean().default(false), autoSwap: z.boolean().default(false),
    }).parse(request.body);
    const p = await store.profile(uid);
    return games.snapshot(games.join(code, p, supportsSnippet, classicVersion ?? 2, supportsSharedClips, autoSwap), uid);
  });
  app.put('/games/:id/clips/:index', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { id, index } = z.object({ id: z.string().uuid(), index: z.coerce.number().int().nonnegative().safe() }).parse(request.params);
    const game = games.get(id, uid);
    if (!game.sharedClips) throw new GameError('本局未启用同步播放片段', 409);
    const proposal = z.object({ url: z.string().optional(), startMs: z.number().int().nonnegative().safe() }).parse(request.body);
    if (game.swap && proposal.url !== game.questions[index]?.track.previewUrl) throw new GameError('试听已更新', 409);
    const startMs = store.claimClipStart(id, index, proposal.startMs);
    if (startMs === undefined) throw new GameError('题目不存在', 404);
    return { startMs };
  });
  app.get('/games/:id', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { id } = z.object({ id: z.string().uuid() }).parse(request.params);
    return games.snapshot(games.get(id, uid), uid);
  });
  app.post('/games/:id/:action', async request => {
    const uid = await authenticate(request.headers.authorization);
    const { id, action } = z.object({ id: z.string().uuid(), action: z.enum(['ready', 'start', 'loaded', 'replace-audio', 'answer', 'leave', 'save']) }).parse(request.params);
    const g = games.get(id, uid);
    switch (action) {
      case 'ready': games.ready(g, uid, z.object({ ready: z.boolean() }).parse(request.body).ready); break;
      case 'start': games.start(g, uid); break;
      case 'replace-audio': {
        const b = z.object({ index: z.number().int().min(0).max(9), url: z.string() }).parse(request.body);
        games.replaceAudio(g, uid, b.index, b.url);
        break;
      }
      case 'loaded': {
        const body = z.object({ audioRevision: z.number().int().optional(), index: z.number().int().min(0).max(9), buffered: z.number().int().min(1).max(10).optional() }).parse(request.body);
        if (g.swap && body.audioRevision !== g.swap.revision) break;
        games.loaded(g, uid, body.index, body.buffered); break;
      }
      case 'answer': {
        const b = z.object({
          index: z.number().int().min(0).max(9), choice: z.number().int().min(-1).max(3),
          url: z.string().optional(), elapsedMs: z.number().int().nonnegative().safe().optional(),
        }).parse(request.body);
        if (g.swap && g.questions[b.index]?.track.previewUrl !== b.url) throw new GameError('试听已更新', 409);
        games.answer(g, uid, b.index, b.choice, b.elapsedMs);
        break;
      }
      case 'leave': games.leave(g, uid); break;
      case 'save': await games.persist(g); break;
    }
    return games.snapshot(g, uid);
  });
  app.get('/leaderboard/entries', async request => {
    const uid = await authenticate(request.headers.authorization);
    const q = z.object({
      kind: z.enum(['global','artist','album','playlist']).default('global'),
      term: z.string().trim().max(80).default(''),
      classicVersion: z.enum(['2','3']).default('3'),
    }).parse(request.query);
    const entries = rankingDirectory(store.db, uid, q.classicVersion, q.kind, q.term);
    if (entries.length || !q.term || q.kind === 'playlist') return { entries };
    const { settings } = clientConfig(store.db, true);
    const region = /[\u3400-\u9fff]/.test(q.term) ? settings.chineseMarket : settings.otherMarket;
    const kinds = q.kind === 'global' ? ['artist','album'] as const : [q.kind] as const;
    const groups = await Promise.allSettled(kinds.map(kind => catalog.search(q.term, kind, region)));
    const matches = groups.flatMap(group => group.status === 'fulfilled' ? group.value : []);
    const failed = groups.find(group => group.status === 'rejected');
    if (!matches.length && failed) throw failed.reason;
    return { entries: matches.slice(0,48) };
  });
  app.get('/leaderboard', async request => {
    const uid = await authenticate(request.headers.authorization);
    const q = z.object({
      classicVersion: z.enum(['2', '3']).default('2'),
      period: z.enum(['day', 'week', 'all']).default('day'),
      scope: z.string().max(100).refine(value => {
        if (['global', 'artist', 'album', 'playlist'].includes(value)) return true;
        const [source, storefront, kind, id, ...extra] = value.split(':');
        return !extra.length && kind !== 'song' && selectionSchema.safeParse({ source, storefront, kind, id }).success;
      }).default('global'),
      offset: z.coerce.number().int().nonnegative().default(0),
      limit: z.coerce.number().int().min(1).max(50).default(50),
      mode: z.enum(['classic', 'snippet']).default('classic'),
      clipSeconds: z.coerce.number().int().min(1).max(10).default(3),
    }).parse(request.query);
    const period = periods(Date.now()).find(p => p.startsWith(q.period))!;
    if (q.mode === 'snippet') return {entries: [], mine: null, total: 0};
    const board = await store.board(`classic-v${q.classicVersion}:${q.scope}:${period}`, uid, q.offset, q.limit);
    return q.scope === 'global' ? { ...board, popularArtists: store.popularArtists() } : board;
  });
  app.get('/live', { websocket: true }, socket => {
    const timeout = setTimeout(() => socket.close(1008, 'Authenticate first'), 10000);
    socket.on('message', async raw => {
      try {
        const message = z.object({ token: z.string().max(4096), gameId: z.string().uuid() }).parse(JSON.parse(raw.toString()));
        const uid = await authenticate(`Bearer ${message.token}`);
        const g = games.get(message.gameId, uid);
        clearTimeout(timeout); peers.set(socket, { uid, gameId: g.id });
        socket.send(JSON.stringify(games.snapshot(g, uid)));
      } catch { socket.close(1008, 'Unable to join game'); }
    });
    socket.on('close', () => { clearTimeout(timeout); peers.delete(socket); });
    socket.on('error', () => peers.delete(socket));
  });
  return { app, games };
}
