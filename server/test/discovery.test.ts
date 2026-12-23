import assert from 'node:assert/strict';
import test from 'node:test';
import { buildApp } from '../src/app.js';
import { SqliteStore } from '../src/sqlite-store.js';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DiscoveryCatalog } from '../src/discovery.js';
import { makeQuestions } from '../src/catalog.js';

test('curated quiz cards and questions use the same playable recordings and audience memberships', async t => {
  const store = new SqliteStore(':memory:');
  t.after(() => store.db.close());
  const previous = process.env.PLAYLIST_PERSONAL_PLAYBACK;
  t.after(() => {
    if (previous === undefined) delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
    else process.env.PLAYLIST_PERSONAL_PLAYBACK = previous;
  });
  process.env.PLAYLIST_PERSONAL_PLAYBACK = '1';
  const network = t.mock.method(globalThis, 'fetch', async () => new Response('', { status: 503 }));
  const catalog = new DiscoveryCatalog(store.db);
  const cards = catalog.themeDirectory();
  for (const card of cards) {
    const { entry, tracks, listing } = await catalog.themeTracks(card);
    assert.ok(card.tags?.length, card.title);
    assert.ok(new Set(tracks.map(s => s.artist)).size >= 4, card.title);
    assert.equal(card.playableCount, tracks.length, card.title);
    assert.equal(entry.playableCount, listing?.length, card.title);
    const titles = new Set(tracks.map(s => s.title));
    const round = makeQuestions(tracks);
    assert.equal(round.length, 10, card.title);
    assert.ok(round.every(q => new Set(q.options).size === 4 && q.options.every(title => titles.has(title))));
  }
  assert.deepEqual(cards.find(c => c.id === 'quiz-anime-openings')?.tags, ['日韩', '影视动漫']);
  assert.equal(network.mock.callCount(), 0);

  const selection = cards.find(c => c.id === 'quiz-rap-00s')!;
  const sample = (await catalog.themeTracks(selection)).tracks[0];
  delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
  const before = await catalog.themeTracks(selection);
  store.db.prepare("INSERT INTO licensed_track_audio(source,track_id,audio_url) VALUES('itunes',?,?)")
    .run(sample.id, 'https://example.org/recording.m4a');
  const after = await catalog.themeTracks(selection);
  assert.equal(after.entry.playableCount, before.tracks.length + 1);
  assert.equal(after.tracks.find(s => s.id === sample.id)?.previewUrl, 'https://example.org/recording.m4a');
  assert.equal(catalog.themeDirectory().find(c => c.id === selection.id)?.playableCount, after.listing!.length);
});

test('theme cards include all credited artists in search and never use imported libraries', async t => {
  const store = new SqliteStore(':memory:');
  const { app } = await buildApp({ mode: 'self-hosted' }, store);
  t.after(async () => { await app.close(); store.db.close(); });
  await store.savePlaylist('old-user', { source: 'netease', id: '123', kind: 'playlist', storefront: 'CN',
    title: '过去公开过的私人歌单', subtitle: '听众' }, true);
  assert.deepEqual(store.db.prepare('PRAGMA foreign_key_check').all(), []);
  const cards = new DiscoveryCatalog(store.db).themeDirectory();
  assert.ok(cards.length >= 14);
  assert.ok(!cards.some(e => e.id === 'mandopop'));
  const first = cards[0];
  const fifth = first.artists![5];
  const matches = (await app.inject('/catalog/search?kind=playlist&term=' + encodeURIComponent(fifth))).json().entries;
  assert.ok(matches.some((e: { id: string }) => e.id === first.id));
  assert.ok(cards.every(c => c.source === 'theme' && c.sourceLabel && c.artwork?.endsWith('.webp')));
  const directory = (await app.inject('/catalog/playlists')).json().entries;
  assert.deepEqual(directory.map((e: { id: string }) => e.id), cards.map(c => c.id));
});

test('a new region and theme added in the database can be opened through the public API', async t => {
  const store = new SqliteStore(':memory:');
  const { app } = await buildApp({ mode: 'self-hosted' }, store);
  t.after(async () => { await app.close(); store.db.close(); });
  const now = Date.now();
  store.db.prepare('INSERT INTO discovery_regions(code,name,position,updated_at,checked_at) VALUES(?,?,?,?,?)')
    .run('JP', '日本', 10, new Date(now).toISOString(), now);
  store.db.prepare(`INSERT INTO discovery_themes(id,title,description,position,storefront,genre_id,artwork,track_count,updated_at,checked_at)
    VALUES(?,?,?,?,?,?,?,?,?,?)`).run('jp-rock', '日系摇滚', '', 20, 'JP', 21, 'https://example.org/jp.webp', 1, new Date(now).toISOString(), now);
  store.db.exec(`INSERT INTO discovery_tracks(storefront,id,title,credit,artwork) VALUES('JP','123','新歌','艺人','');
    INSERT INTO discovery_theme_tracks(theme_id,position,storefront,track_id) VALUES('jp-rock',1,'JP','123')`);
  const region = await app.inject('/catalog/artists/discover?storefront=JP');
  assert.ok(region.json().regions.some((r: { code: string }) => r.code === 'JP'));
  const search = await app.inject('/catalog/search?kind=playlist&storefront=JP&term=' + encodeURIComponent('日系摇滚'));
  const [theme] = search.json().entries;
  const detail = await app.inject({ method: 'POST', url: '/catalog/tracks', payload: theme });
  assert.equal(detail.statusCode, 200);
  assert.equal(detail.json().listing[0].title, '新歌');
});

test('current genre feed supplies tracks, ranked artists follow song chart order, and only real source IDs reach games', async t => {
  const store = new SqliteStore(':memory:');
  const { app } = await buildApp({ mode: 'self-hosted' }, store);
  t.after(async () => { await app.close(); store.db.close(); });
  t.mock.method(Date, 'now', () => Date.UTC(2026, 10, 25, 15));
  const original = process.env.PLAYLIST_PERSONAL_PLAYBACK;
  t.after(() => {
    if (original === undefined) delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
    else process.env.PLAYLIST_PERSONAL_PLAYBACK = original;
  });
  t.mock.method(globalThis, 'fetch', async (input: string | URL) => {
    const url = new URL(input);
    if (url.hostname === 'rss.marketingtools.apple.com') {
      return Response.json({ feed: { updated: '2026-11-25T06:00:00Z', results: [
        { artistId: '300117743', artistName: '周杰伦' }, { artistId: '300117743', artistName: '重复作品' },
        { artistId: '83405200', artistName: '孙燕姿' },
      ] } });
    }
    assert.equal(url.hostname, 'itunes.apple.com');
    assert.match(url.pathname, /\/hk\/rss\/topsongs\/limit=50\/genre=1251\/json$/);
    return Response.json({ feed: { updated: { label: '2026-11-25' }, entry: Array.from({ length: 5 }, (_, i) => ({
      id: { attributes: { 'im:id': String(100 + i) } }, 'im:name': { label: '粤语新歌 ' + i },
      'im:artist': { label: '艺人', attributes: { href: 'https://music.apple.com/hk/artist/83405200' } },
      'im:image': [], link: [{ attributes: { href: 'https://example.org/' + i + '.m4a', type: 'audio/x-m4a' } }],
    })) } });
  });
  process.env.PLAYLIST_PERSONAL_PLAYBACK = '1';
  // An operator may independently relist a legacy chart-backed selection.
  store.db.prepare('UPDATE discovery_themes SET listed=1 WHERE id=?').run('cantopop');
  const selection = { source: 'theme', kind: 'playlist', storefront: 'HK', id: 'cantopop' };
  const response = await app.inject({ method: 'POST', url: '/catalog/tracks', payload: selection });
  assert.equal(response.statusCode, 200);
  const { entry, tracks, listing } = response.json();
  assert.equal(entry.playableCount, 5);
  assert.deepEqual(tracks.map((s: { id: string }) => s.id), ['100', '101', '102', '103', '104']);
  assert.equal(listing.length, 5);
  assert.equal(new DiscoveryCatalog(store.db).themeDirectory().find(e => e.id === 'cantopop')?.playableCount, tracks.length);
  const guest = store.issueGuest();
  const room = await app.inject({ method: 'POST', url: '/games',
    headers: { authorization: 'Bearer ' + guest.access_token }, payload: { selection, room: true } });
  assert.equal(room.json().audio.length, 5);
  delete process.env.PLAYLIST_PERSONAL_PLAYBACK;
  assert.equal((await app.inject({ method: 'POST', url: '/catalog/tracks', payload: selection })).json().entry.playableCount, 0);
  assert.equal(new DiscoveryCatalog(store.db).themeDirectory().find(e => e.id === 'cantopop')?.playableCount, 0);
  t.mock.method(Date, 'now', () => Date.UTC(2027, 0, 1));
  const singers = (await app.inject('/catalog/artists/discover?storefront=TW')).json();
  assert.deepEqual(singers.popular.map((a: { id: string }) => a.id), ['300117743', '83405200']);
  assert.ok(singers.featured.every((a: { source: string; artwork: string }) => a.source === 'itunes' && a.artwork.startsWith('https:')));
  assert.match(singers.sourceLabel, /台湾/);
});

test('album discovery preserves regional chart order and only lists full albums with verified counts', async t => {
  const store = new SqliteStore(':memory:');
  const { app } = await buildApp({ mode: 'self-hosted' }, store);
  t.after(async () => { await app.close(); store.db.close(); });
  let now = Date.UTC(2027, 1, 1);
  t.mock.method(Date, 'now', () => now);
  const titles = ['第一张', 'Remixes - Single', '迷你 - EP', '曲目太少', '第二张', '未在目录发行', '同歌手第三张', '另一位歌手'];
  t.mock.method(globalThis, 'fetch', async (input: string | URL) => {
    if (now > Date.UTC(2027, 1, 1)) return new Response('', { status: 503 });
    const url = new URL(input);
    if (url.hostname === 'rss.marketingtools.apple.com') {
      assert.match(url.pathname, /cn\/music\/most-played\/50\/albums.json$/);
      return Response.json({ feed: { updated: new Date(now).toISOString(), results: titles.map((name, index) => ({
        name, id: String(201 + index), artistName: index === 7 ? '另一位歌手' : '歌手',
        kind: 'albums', artworkUrl100: 'https://example.org/100x100bb.jpg',
      })) } });
    }
    assert.equal(url.hostname, 'itunes.apple.com');
    assert.equal(url.searchParams.get('id'), '201,204,205,206,207,208');
    assert.equal(url.searchParams.get('country'), 'TW');
    return Response.json({ results: [
      { collectionId: 205, collectionType: 'Album', trackCount: 11 },
      { collectionId: 204, collectionType: 'Album', trackCount: 3 },
      { collectionId: 201, collectionType: 'Album', trackCount: 4 },
      { collectionId: 207, collectionType: 'Album', trackCount: 9 },
      { collectionId: 208, collectionType: 'Album', trackCount: 16 },
    ] });
  });
  const current = (await app.inject('/catalog/albums/discover?collection=chart')).json();
  assert.deepEqual(current.entries.map((a: { id: string; trackCount: number }) => [a.id, a.trackCount]),
    [['201', 4], ['205', 11], ['208', 16]]);
  assert.equal(current.sourceLabel, '选自 Apple Music 中国大陆热门专辑榜');
  assert.ok(current.entries.every((a: { kind: string; storefront: string }) => a.kind === 'album' && a.storefront === 'TW'));
  assert.equal(current.updatedAt, new Date(now).toISOString());
  now += 86400000;
  const saved = (await app.inject('/catalog/albums/discover?storefront=CN&collection=chart')).json();
  assert.deepEqual(saved.entries, current.entries);
  assert.equal(saved.updatedAt, current.updatedAt);
  assert.ok(saved.notice);
});

test('discovery metadata stays editable, ordered and independent across opens and databases', async t => {
  const { mkdtempSync, rmSync } = await import('node:fs');
  const { tmpdir } = await import('node:os');
  const { join } = await import('node:path');
  const dir = mkdtempSync(join(tmpdir(), 'riffrush-discovery-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  t.mock.method(Date, 'now', () => Date.UTC(2026,10,25,11,20));
  const path = join(dir, 'test.sqlite');
  const first = new SqliteStore(path);
  const originalCount = new DiscoveryCatalog(first.db).themeDirectory().length;
  first.db.exec(`
    UPDATE discovery_themes SET title='新编歌单', description='来自数据库', position=-1 WHERE id='quiz-mp3';
    DELETE FROM discovery_themes WHERE id='quiz-cassette';
    INSERT INTO discovery_theme_credits VALUES('quiz-mp3',100,'额外演出者');
    UPDATE discovery_regions SET name='地区名已修改' WHERE code='CN';
    DELETE FROM discovery_album_recommendations WHERE position=0 AND region='CN';
  `);
  new DiscoveryCatalog(first.db).saveArtistPortrait('300117743', 'https://example.org/new.jpg');
  first.db.close();

  const second = new SqliteStore(path), other = new SqliteStore(':memory:');
  t.after(() => { second.db.close(); other.db.close(); });
  const catalog = new DiscoveryCatalog(second.db), isolated = new DiscoveryCatalog(other.db);
  assert.equal(catalog.themeDirectory().length, originalCount - 1);
  assert.equal(catalog.themeDirectory()[0].title, '新编歌单');
  assert.equal(catalog.themeDirectory('额外演出者')[0].subtitle, '来自数据库');
  assert.equal(isolated.themeDirectory().length, originalCount);
  const artists = await catalog.discoverArtists('CN');
  assert.deepEqual(artists.regions.map(r => r.code), ['CN','HK','TW','US']);
  assert.equal(artists.regions[0].name, '地区名已修改');
  assert.equal(artists.featured.find(a => a.id === '300117743')?.artwork, 'https://example.org/new.jpg');
  assert.notEqual(isolated.knownArtistPortrait('300117743'), catalog.knownArtistPortrait('300117743'));
  assert.equal((await catalog.discoverAlbums('chart')).entries.length, 15);
  assert.equal((await isolated.discoverAlbums('chart')).entries.length, 16);
  const version = (await catalog.discoverAlbums('chart')).updatedAt;
  t.mock.method(Date, 'now', () => Date.UTC(2027, 0, 1));
  t.mock.method(globalThis, 'fetch', async () => Response.json({feed: {updated: version, results: []}}));
  const unchanged = await catalog.discoverAlbums('chart');
  assert.equal(unchanged.entries.length, 15);
  assert.equal(unchanged.notice, undefined);
  assert.deepEqual(second.db.prepare('PRAGMA foreign_key_check').all(), []);
});

test('theme recordings survive refresh failure and a response cannot land on a reconfigured theme', async t => {
  const store = new SqliteStore(':memory:');
  t.after(() => store.db.close());
  const selection = { source:'theme', kind:'playlist', id:'cantopop', storefront:'HK' } as const;
  const rows = [1,2,3,4].map(id => ({
    id:{attributes:{'im:id':String(id)}}, 'im:name':{label:'歌曲 ' + id}, 'im:artist':{label:'歌手'},
    'im:image':[], link:[{attributes:{type:'audio/x-m4a',href:'https://example.org/preview' + id}}],
  }));
  let now = Date.UTC(2026,10,25,15);
  t.mock.method(Date,'now',() => now);
  const respond = t.mock.method(globalThis, 'fetch', async () => Response.json({ feed:{ updated:{label:'2026-11-25'}, entry:rows } }));
  const catalog = new DiscoveryCatalog(store.db);
  await catalog.themeTracks(selection);
  assert.equal(store.db.prepare('SELECT count(*) AS n FROM discovery_theme_tracks WHERE theme_id=?').get('cantopop')?.n, 4);
  now += 86400000;
  respond.mock.mockImplementation(async () => new Response('', {status:503}));
  const offline = await new DiscoveryCatalog(store.db).themeTracks(selection);
  assert.deepEqual(offline.listing!.map(s => s.catalogTrackId), ['1','2','3','4']);
  assert.ok(offline.notice);

  const waiting = Promise.withResolvers<Response>();
  respond.mock.mockImplementation(() => waiting.promise);
  const inflight = catalog.themeTracks(selection);
  store.db.prepare('UPDATE discovery_themes SET genre_id=? WHERE id=?').run(999, 'cantopop');
  waiting.resolve(Response.json({ feed:{ updated:{label:'2026-11-25'}, entry:rows } }));
  await assert.rejects(inflight, /来源已更改/);
  assert.equal(store.db.prepare('SELECT count(*) AS n FROM discovery_theme_tracks WHERE theme_id=?').get('cantopop')?.n, 0);
  assert.equal(store.db.prepare('SELECT count(*) AS n FROM discovery_theme_counts WHERE theme_id=?').get('cantopop')?.n, 0);
});
