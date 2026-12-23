import assert from 'node:assert/strict';
import test from 'node:test';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { buildApp } from '../src/app.js';
import { type CatalogDetail, type CatalogEntry } from '../src/catalog.js';
import { LocalStore } from '../src/store.js';
import { SqliteStore } from '../src/sqlite-store.js';
import { readImportedTracks } from '../src/import-tracks.js';

test('imports are private, repeatable and playable in solo and invited rooms', async t => {
  const store = new SqliteStore(':memory:');
  const { app } = await buildApp({ mode: 'self-hosted' }, store);
  t.after(async () => { await app.close(); store.db.close(); });
  const header = () => ({ authorization: 'Bearer ' + store.issueGuest().access_token });
  const owner = header(), friend = header();
  const songIds = [101, 102, 103, 104, 105];
  const metadata = { id: 2860516012, name: '测试歌单', creator: { nickname: '作者' },
    coverImgUrl: 'https://example.org/cover.jpg', trackCount: 5, tags: ['华语'] };
  const tracks = songIds.map(id => ({
    id, name: '歌' + id, artists: [{ name: '歌手' }], album: {},
  }));
  let providerOffline = false;
  t.mock.method(globalThis, 'fetch', async (url: URL) => {
    if (providerOffline) return new Response('', { status: 503 });
    if (url.hostname === 'itunes.apple.com') {
      const term = url.searchParams.get('term');
      const songs = term === '歌手' ? [
        [801, '歌101 (電影《測試》片尾曲)', '歌手'],
        [803, '歌103 (Live)', '歌手'],
        [804, '歌104', '另一位歌手'],
        [805, '歌105 (Remix)', '歌手'],
      ] : term === '歌102 歌手' ? [[802, '歌102', '歌手']] : [];
      return Response.json({ results: songs.map(([trackId, trackName, artistName]) => ({
        kind: 'song', trackId, trackName, artistName, previewUrl: 'https://example.org/promo.m4a',
      })) });
    }
    if (url.pathname === '/api/playlist/list') return new Response('', { status: 503 });
    if (url.pathname === '/api/v6/playlist/detail') return Response.json({
      code: 200, playlist: { ...metadata, privacy: 0, trackIds: songIds.map(id => ({ id })) },
    });
    assert.equal(url.pathname, '/api/song/detail');
    return Response.json({ code: 200, songs: tracks });
  });
  const text = '分享歌单: 测试歌单 https://music.163.com/m/playlist?id=2860516012&creatorId=538828994';
  const importOptions = { method: 'POST' as const, url: '/me/playlists/import', payload: { text } };
  assert.equal((await app.inject(importOptions)).statusCode, 401);
  const imported = (await app.inject({ ...importOptions, headers: owner })).json();
  assert.equal(imported.entry.published, false);
  assert.equal(imported.entry.playableCount, 0);
  assert.equal(imported.entry.recognizedCount, 2);
  assert.deepEqual(imported.listing.map((s: { catalogTrackId?: string }) => s.catalogTrackId),
    ['801', '802', undefined, undefined, undefined]);
  assert.equal(imported.listing.length, 5);
  const ownerId = store.guest(owner.authorization.slice('Bearer '.length))!;
  const friendId = store.guest(friend.authorization.slice('Bearer '.length))!;
  assert.deepEqual(readImportedTracks(store.db, ownerId, '2860516012', false)?.listing, imported.listing);
  assert.equal(readImportedTracks(store.db, friendId, '2860516012', false), undefined);
  const previousPlayback = process.env.PLAYLIST_PERSONAL_PLAYBACK;
  try {
    process.env.PLAYLIST_PERSONAL_PLAYBACK = '1';
    const personal = (await app.inject({ ...importOptions, headers: owner })).json();
    assert.equal(personal.entry.playableCount, 2);
    assert.deepEqual(personal.tracks.map((track: { id: string }) => track.id), ['101', '102']);
    assert.equal(personal.tracks[0].previewUrl, 'https://example.org/promo.m4a');
    assert.deepEqual(readImportedTracks(store.db, ownerId, '2860516012', true)?.tracks, personal.tracks);
    assert.deepEqual(readImportedTracks(store.db, ownerId, '2860516012', false)?.tracks, []);
    providerOffline = true;
    const detailRequest = { method: 'POST' as const, url: '/catalog/tracks', payload: personal.entry };
    assert.deepEqual((await app.inject({ ...detailRequest, headers: owner })).json().tracks, personal.tracks);
    assert.equal((await app.inject({ ...detailRequest, headers: friend })).statusCode, 422);
    assert.equal((await app.inject(detailRequest)).statusCode, 422);
    delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
    assert.equal((await app.inject({ ...detailRequest, headers: owner })).statusCode, 422);
  } finally {
    providerOffline = false;
    if (previousPlayback === undefined) delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
    else process.env.PLAYLIST_PERSONAL_PLAYBACK = previousPlayback;
  }
  const start = (room: boolean) => app.inject({ method: 'POST', url: '/games', headers: owner,
    payload: { selection: imported.entry, room, classicVersion: 3 } });
  assert.equal((await start(false)).statusCode, 422);
  assert.equal((await start(true)).statusCode, 422);
  const directory = async (category = '') => (await app.inject('/catalog/playlists' +
    (category ? '?category=' + encodeURIComponent(category) : ''))).json();
  assert.ok((await directory()).entries.every((e: CatalogEntry) => e.source === 'theme'));
  const publication = (headers: typeof owner, published: boolean) => app.inject({
    method: 'PUT', url: '/me/playlists/2860516012/publication', headers, payload: { published },
  });
  const preflight = await app.inject({ method: 'OPTIONS', url: '/me/playlists/2860516012/publication',
    headers: { origin: 'http://localhost:7357', 'access-control-request-method': 'PUT' } });
  assert.match(String(preflight.headers['access-control-allow-methods']), /\bPUT\b/);
  assert.equal((await publication(friend, true)).statusCode, 404);
  assert.equal((await publication(owner, true)).statusCode, 410);
  assert.equal((await directory()).entries.some((e: CatalogEntry) => e.id === imported.entry.id), false);
  assert.equal((await app.inject({ url: '/me/playlists', headers: friend })).json().entries.length, 0);
  const addAudio = store.db.prepare('INSERT INTO licensed_track_audio (source,track_id,audio_url) VALUES (?,?,?)');
  for (const id of songIds.slice(0, 4)) {
    addAudio.run(id === 101 ? 'itunes' : 'netease', id === 101 ? '801' : String(id), 'https://example.org/' + id + '.m4a');
  }
  const updated = (await app.inject({ ...importOptions, headers: owner })).json();
  assert.equal(updated.entry.playableCount, 4);
  assert.equal(updated.entry.published, false);
  assert.equal((await app.inject({ url: '/me/playlists', headers: owner })).json().entries.length, 1);
  assert.equal((await publication(owner, false)).statusCode, 200);
  assert.deepEqual(readImportedTracks(store.db, ownerId, '2860516012', false)?.tracks, updated.tracks);
  assert.ok((await directory()).entries.every((e: CatalogEntry) => e.source === 'theme'));
  const solo = (await start(false)).json();
  assert.equal(solo.audio.length, 4);
  await app.inject({ method: 'POST', url: '/games/' + solo.id + '/leave', headers: owner });
  const room = (await start(true)).json();
  assert.match(room.code, /^\d{6}$/);
  const joined = await app.inject({ method: 'POST', url: '/rooms/join', headers: friend,
    payload: { code: room.code, classicVersion: 3 } });
  assert.equal(joined.json().players.length, 2);
  assert.deepEqual(joined.json().audio, room.audio);
});

test('both stores retain an imported playlist and its publication state after restart', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'riff-library-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const entry: CatalogEntry = { source: 'netease', id: '123', kind: 'playlist', storefront: 'CN',
    title: '已导入', subtitle: '作者' };
  for (const type of ['local', 'sqlite']) {
    const file = join(dir, type);
    const store = type === 'local' ? new LocalStore(file) : new SqliteStore(file);
    await store.savePlaylist('first', entry, true);
    await store.savePlaylist('second', entry);
    if (store instanceof SqliteStore) store.db.close();
    const restored = type === 'local' ? new LocalStore(file) : new SqliteStore(file);
    if (restored instanceof LocalStore) await restored.load();
    assert.equal(restored.playlists('first')[0].published, true);
    assert.equal(restored.playlists('second')[0].published, false);
    assert.deepEqual(restored.playlists('unrelated-user'), []);
    if (restored instanceof SqliteStore) restored.db.close();
  }
});


test('reimport replaces the ordered track snapshot and rolls back metadata and recordings together', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'riff-import-tracks-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const file = join(dir, 'library.sqlite');
  const store = new SqliteStore(file);
  const entry: CatalogEntry = { source: 'netease', id: '123', kind: 'playlist', storefront: 'CN', title: '初版', subtitle: '作者' };
  const detail: CatalogDetail = { entry,
    listing: [{id: '11', title: '第一首', artist: '艺人'}, {id: '12', title: '第二首', artist: '艺人', catalogTrackId: '42'}],
    tracks: [{source: 'netease', id: '12', title: '第二首', artist: '艺人', artwork: '', previewUrl: 'https://example.org/match'}] };
  await store.savePlaylist('owner', entry);
  assert.equal(readImportedTracks(store.db, 'owner', entry.id, false), undefined);
  await store.savePlaylist('owner', entry, undefined, detail);
  const revised: CatalogDetail = { entry: { ...entry, title: '更新后' }, tracks: [], listing: [
    {id: '12', title: '第二首', artist: '艺人', catalogTrackId: '42'},
    {id: '13', title: '新歌', artist: '艺人'},
  ] };
  await store.savePlaylist('owner', revised.entry, undefined, revised);
  store.db.exec(`CREATE TRIGGER abort_playlist_edit BEFORE INSERT ON playlist_import_tracks
    WHEN NEW.source_track_id='invalid' BEGIN SELECT RAISE(ABORT, 'fixture'); END`);
  const invalid: CatalogDetail = {entry: {...entry, title: '失败的更新'}, tracks: [],
    listing: [{id:'invalid', title:'错误', artist: '艺人'}]};
  await assert.rejects(store.savePlaylist('owner', invalid.entry, undefined, invalid), /fixture/);
  store.db.close();

  const reopened = new SqliteStore(file);
  t.after(() => reopened.db.close());
  assert.equal(reopened.playlists('owner')[0].title, revised.entry.title);
  assert.deepEqual(readImportedTracks(reopened.db, 'owner', entry.id, false), { listing: revised.listing, tracks: [] });
  assert.equal(readImportedTracks(reopened.db, 'other', entry.id, false), undefined);
});
