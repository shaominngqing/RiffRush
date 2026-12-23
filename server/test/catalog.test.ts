import test from 'node:test';
import assert from 'node:assert/strict';
import { ITunesCatalog } from '../src/catalog.js';
import { buildApp } from '../src/app.js';
import { LocalStore, SqliteStore } from '../src/sqlite-store.js';

test('Xu Song is searchable by his verified playable edition when Apple search is unavailable', async t => {
  const store = new LocalStore(':memory:');
  t.after(() => store.db.close());
  const catalog = new ITunesCatalog(store.db);
  const upstream = t.mock.method(globalThis, 'fetch', async () => new Response('', { status: 503 }));
  const [artist] = await catalog.search('許嵩', 'artist', 'HK', false);
  assert.equal(artist.title, '许嵩');
  assert.equal(artist.id, '601736777');
  assert.equal(artist.storefront, 'TW');
  assert.ok(artist.playableCount! >= 10);
  upstream.mock.mockImplementation(async () => Response.json({results: [
    {artistId: 601736777, artistName: '許嵩'}, {artistId: 6793415115, artistName: '徐嵩'},
  ]}));
  const online = await catalog.search('许嵩', 'artist', 'HK', false);
  assert.deepEqual(online.map(a => [a.title,a.storefront]), [['许嵩','TW'],['徐嵩','HK']]);
});

test('search returns usable entries before covers and reuses metadata for enrichment', async t => {
  const calls: URL[] = [];
  const cover = Promise.withResolvers<Response>();
  t.mock.method(globalThis, 'fetch', async (input: URL) => {
    calls.push(input);
    if (input.pathname === '/lookup') return cover.promise;
    return Response.json({ results: [{ artistId: 1, artistName: '測試歌手' }] });
  });
  const store = new SqliteStore(':memory:');
  t.after(() => store.db.close());
  const catalog = new ITunesCatalog(store.db);
  const fast = await catalog.search('测试', 'artist', 'HK', false);
  assert.equal(fast[0].title, '测试歌手');
  assert.equal(fast[0].artwork, undefined);
  assert.deepEqual(calls.map(url => url.pathname), ['/search']);
  const enriched = catalog.search('测试', 'artist', 'HK');
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(calls.map(url => url.pathname), ['/search', '/lookup']);
  cover.resolve(Response.json({ results: [{ artistId: 1, artworkUrl100: 'https://example.com/100x100.jpg' }] }));
  assert.equal((await enriched)[0].artwork, 'https://example.com/600x600.jpg');
});

test('cover failure preserves results and HTTP artwork flag keeps legacy behavior', async t => {
  t.mock.method(globalThis, 'fetch', async (url: URL) => url.pathname === '/lookup'
    ? new Response('', { status: 503 })
    : Response.json({ results: [{ artistId: 1, artistName: '测试歌手' }] }));
  const flags: (boolean | undefined)[] = [];
  const store = new LocalStore(':memory:');
  const catalog = new ITunesCatalog(store.db);
  const search = catalog.search.bind(catalog);
  catalog.search = async (term, kind, storefront, artwork) => {
    flags.push(artwork);
    return search(term, kind, storefront, artwork);
  };
  const { app } = await buildApp({ mode: 'local', localSecret: 'test' }, store, catalog);
  t.after(async () => { await app.close(); store.db.close(); });
  for (const suffix of ['&artwork=false', '', '&artwork=true']) {
    const response = await app.inject({ url: `/catalog/search?term=test${suffix}` });
    assert.equal(response.statusCode, 200);
    assert.equal(response.json().entries[0].title, '测试歌手');
  }
  assert.deepEqual(flags, [false, true, true]);
  assert.equal((await app.inject({ url: '/catalog/search?term=test&artwork=invalid' })).statusCode, 400);
});

test('previously saved studio playlists still open and play in rooms', async t => {
  const store = new SqliteStore(':memory:');
  const { app, games } = await buildApp({mode:'self-hosted'}, store);
  t.after(async () => { await app.close(); store.db.close(); });
  const saved = { source: 'studio', storefront: 'CN', kind: 'playlist', id: 'melodies' };
  const detail = await app.inject({ method: 'POST', url: '/catalog/tracks', payload: saved });
  const demo = detail.json().entry;
  assert.equal(demo.id, saved.id);
  const guest = (await app.inject({method:'POST', url:'/auth/guest'})).json();
  const headers = {authorization:'Bearer ' + guest.access_token};
  const result = await app.inject({method:'POST',url:'/games',headers,payload:{selection:demo,room:true,mode:'snippet',clipSeconds:4}});
  assert.equal(result.statusCode,200);
  assert.equal(result.json().audio.length,6);
  assert.match(result.json().code,/^\d{6}$/);
  const game = games.get(result.json().id, guest.sub);
  const other = (await app.inject({method:'POST',url:'/auth/guest'})).json();
  const join = await app.inject({method:'POST',url:'/rooms/join',headers:{authorization:'Bearer '+other.access_token},payload:{code:game.code,supportsSnippet:true}});
  assert.equal(join.json().players.length,2);
  for(const p of game.players) games.ready(game,p.uid,true);
  games.start(game,guest.sub);
  for(const p of game.players) games.loaded(game,p.uid,0,6);
  for(let n=0;n<6;n++) {
    game.startsAt=Date.now()-100;
    for(const p of game.players) games.answer(game,p.uid,n,game.questions[n].correct);
    game.deadline=Date.now(); games.tick();
  }
  await games.persist(game);
  for(const [scope, count] of [['studio:CN:playlist:melodies',0],['global',0]] as const) {
    const board = await app.inject({url:'/leaderboard?period=all&mode=snippet&clipSeconds=4&scope='+scope,headers});
    assert.equal(board.statusCode,200);
    assert.equal(board.json().entries.length,count);
  }
});

test('Apple catalog follows track pages and only offers matched game recordings',async t=>{
  const { playlistDetail }=await import('../src/playlists.js');
  const entry={source:'applemusic', storefront:'CN', kind:'playlist', id:'pl.7094457cee324d6ebb28388ccaeca7f3'} as const;
  const { db } = new SqliteStore(':memory:');
  const previousToken = process.env.APPLE_MUSIC_DEVELOPER_TOKEN;
  t.after(() => {
    db.close();
    if (previousToken === undefined) delete process.env.APPLE_MUSIC_DEVELOPER_TOKEN;
    else process.env.APPLE_MUSIC_DEVELOPER_TOKEN = previousToken;
  });
  delete process.env.APPLE_MUSIC_DEVELOPER_TOKEN;
  assert.equal((await playlistDetail(db, entry)).tracks.length, 0);
  process.env.APPLE_MUSIC_DEVELOPER_TOKEN = 'fixture';
  db.exec("INSERT INTO licensed_track_audio (source,track_id,audio_url) VALUES ('itunes','2','https://example.org/licensed.m4a')");
  let requests=0;
  t.mock.method(globalThis,'fetch',async ()=>{
    requests++;
    return Response.json({next:requests===1?'/v1/catalog/cn/next':undefined,data:[{
      id:String(requests),type:'songs',attributes:{name:'歌 '+requests,artistName:'演唱者',previews:[{url:'https://example.org/promo.m4a'}]},
    }]});
  });
  const result=await playlistDetail(db, entry);
  assert.equal(result.listing?.length,2);
  assert.deepEqual(result.tracks.map(t=>t.previewUrl),['https://example.org/licensed.m4a']);
});

test('legacy playlist selections keep their bundled recordings', async t => {
  const { access } = await import('node:fs/promises');
  const { playlistDetail } = await import('../src/playlists.js');
  const { selectionSchema, makeQuestions } = await import('../src/catalog.js');
  const { db } = new SqliteStore(':memory:');
  t.after(() => db.close());
  const pools = new Set<string>();
  const rows = db.prepare("SELECT external_id FROM classic_playlists WHERE source='studio' ORDER BY position").all();
  assert.equal(rows.length, 9);
  for (const row of rows) {
    const selection = selectionSchema.parse({ source: 'studio', storefront: 'CN', kind: 'playlist', id: row.external_id });
    const { entry, tracks } = await playlistDetail(db, selection);
    pools.add(tracks.map(row => row.id).sort().join('/'));
    assert.equal(tracks.length, entry.trackCount);
    const questions = makeQuestions(tracks, true);
    assert.ok(questions.length >= 4);
    assert.equal(questions.length, Math.min(10, tracks.length));
    await Promise.all([entry.artwork!, ...tracks.map(t => t.previewUrl)]
      .map(url => access(new URL('../../mobile/' + url.slice(6), import.meta.url))));
  }
  assert.equal(pools.size, rows.length);
});

test('classic playlist edits, recording matches and licensed audio survive reopening the database', async t => {
  const { mkdtemp, rm } = await import('node:fs/promises');
  const { tmpdir } = await import('node:os');
  const { join } = await import('node:path');
  const { playlistDetail, importLegacyLicensedAudio, licensedPlaylistAudio } = await import('../src/playlists.js');
  const { matchBundledRecording } = await import('../src/studio-playlists.js');
  const dir = await mkdtemp(join(tmpdir(), 'riff-classic-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const file = join(dir, 'studio.sqlite');
  const { db } = new SqliteStore(file);
  const selection = { source: 'studio', kind: 'playlist', storefront: 'CN', id: 'melodies' } as const;
  const recording = 'asset:assets/melodies/USUAN1100772.m4a';
  assert.equal(matchBundledRecording(db, '  sneaky snitch  ', 'KEVIN MACLEOD'), recording);
  assert.equal(matchBundledRecording(db, '小星星', '法国民谣'), undefined);
  db.exec(`UPDATE classic_playlists SET title='新标题' WHERE external_id='melodies';
    UPDATE classic_playlist_tracks SET position=0 WHERE recording_id='2' AND playlist_key=(
      SELECT playlist_key FROM classic_playlists WHERE external_id='melodies');
    DELETE FROM studio_recording_matches WHERE title='Sneaky Snitch';
    DELETE FROM classic_playlists WHERE external_id='meme'`);
  importLegacyLicensedAudio(db, '{"123":"https://example.org/apple.m4a","netease:123":"https://example.org/ncm.m4a"}');
  db.close();

  const restored = new SqliteStore(file);
  const other = new SqliteStore(':memory:');
  t.after(() => { restored.db.close(); other.db.close(); });
  const { entry, tracks } = await playlistDetail(restored.db, selection);
  assert.equal(entry.title, '新标题');
  assert.equal(tracks[0].id, '2');
  await assert.rejects(playlistDetail(restored.db, { ...selection, id: 'meme' }), /找不到/);
  assert.equal(matchBundledRecording(restored.db, 'Sneaky Snitch', 'Kevin MacLeod'), undefined);
  assert.deepEqual(licensedPlaylistAudio(restored.db), {
    '123': 'https://example.org/apple.m4a', 'netease:123': 'https://example.org/ncm.m4a',
  });
  assert.equal(matchBundledRecording(other.db, 'Sneaky Snitch', 'Kevin MacLeod'), recording);
  assert.deepEqual(licensedPlaylistAudio(other.db), {});
});
