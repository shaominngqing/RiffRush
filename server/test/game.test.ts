import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Games, points } from '../src/game.js';
import { simplified, makeQuestions, uniqueTracks, type MusicCatalog, type Track, type CatalogEntry } from '../src/catalog.js';
import { LocalStore, periods } from '../src/store.js';
import { buildApp } from '../src/app.js';
import WebSocket from 'ws';
import { SqliteStore } from '../src/sqlite-store.js';

const entry: CatalogEntry = { source: 'itunes', id: '1', kind: 'artist', storefront: 'HK', title: '测试歌手', subtitle: '专场' };
const tracks: Track[] = Array.from({ length: 15 }, (_, i) => ({ source: 'itunes', id: `${i}`, title: `歌 ${i}`, artist: '测试', artwork: 'https://example.com/cover/' + i, previewUrl: 'https://example.com/music.m4a' }));
const catalog: MusicCatalog = { async search() { return [entry]; }, async tracks() { return { entry, tracks }; } };
async function store() { const dir = await mkdtemp(join(tmpdir(), 'riffrush-test-')); const s = new LocalStore(join(dir, 'db.json')); await s.load(); return s; }
const p = { uid: 'player-one', nickname: '听友', avatar: 0 };

test('playlist replays exhaust unheard tracks before rotating, including after reopening the database', async t => {
  const playlist: CatalogEntry = { source: 'theme', kind: 'playlist', id: 'quiz-replay', storefront: 'TW', title: '题单', subtitle: '' };
  const pool = Array.from({length: 27}, (_, i) => ({ ...tracks[0], id: String(i), title: '曲目 ' + i, artist: '歌手 ' + i, artwork: 'https://example.com/cover/' + i }));
  const dir = await mkdtemp(join(tmpdir(), 'riff-replay-'));
  t.after(() => rm(dir, {recursive:true, force:true}));
  const path = join(dir, 'test.sqlite');
  let now = 10000;
  let db = new SqliteStore(path);
  const engine = () => {
    const games = new Games({ async tracks() { return {entry: playlist, tracks: pool}; } }, db, () => now);
    games.onChange = game => db.saveRoom(game);
    return games;
  };
  let games = engine();
  async function play() {
    const game = await games.create(p, playlist, false);
    games.loaded(game, p.uid, 0);
    for (const [i, q] of game.questions.entries()) {
      now = game.startsAt + 1000;
      games.answer(game, p.uid, i, q.correct);
      now = game.deadline;
      games.tick();
    }
    await games.persist(game);
    return game.questions.map(q => q.track.id);
  }
  try {
    const first = await play();
    db.db.close();
    db = new SqliteStore(path);
    games = engine();
    const restored = db.restoreRooms(now)[0];
    for (const q of restored.questions) {
      assert.deepEqual(q.optionArtists, q.options.map(title => pool.find(t => t.title === title)!.artist));
      assert.deepEqual(q.optionArtwork, q.options.map(title => pool.find(t => t.title === title)!.artwork));
    }
    const second = await play();
    assert.equal(new Set([...first, ...second]).size, 20);
    const third = await play();
    assert.equal(new Set([...first, ...second, ...third.slice(0, 7)]).size, 27);
    assert.ok(third.slice(7).every(id => first.includes(id)));
    assert.equal(db.playlistLastPlayed('another-player', playlist).size, 0);
    assert.equal(db.playlistLastPlayed(p.uid, { ...playlist, id: 'other' }).size, 0);

    const guest = { ...p, uid: 'another-player' };
    const short = await games.create(guest, playlist, false, 'snippet');
    games.loaded(short, guest.uid, 0);
    now = short.startsAt + 100;
    games.leave(short, guest.uid);
    assert.deepEqual([...db.playlistLastPlayed(guest.uid, playlist).keys()], [short.questions[0].track.id]);
  } finally { db.db.close(); }
});

test('deduplicates recordings and builds ten unique questions with one correct choice', () => {
  const pool = [...tracks, { ...tracks[0], id: 'duplicate', title: '歌 0 (Live)' }];
  assert.equal(uniqueTracks(pool).length, 15);
  const questions = makeQuestions(pool);
  assert.equal(new Set(questions.map(q => q.track.id)).size, 10);
  for (const q of questions) { assert.equal(new Set(q.options).size, 4); assert.equal(q.options[q.correct], q.track.title); }
  assert.throws(() => makeQuestions(tracks.slice(0, 9)), /不足/);
});
test('single game: no answers leaked, reject early/foreign/duplicate submissions, server score persists once', async () => {
  let now = Date.UTC(2026, 10, 24); const s = await store(); const engine = new Games(catalog, s, () => now);
  const created = now;
  const g = await engine.create(p, entry, false);
  assert.throws(() => engine.get(g.id, 'stranger'), /不在/);
  const first = engine.snapshot(g, p.uid).question!;
  assert.equal(first.correct, undefined);
  assert.deepEqual(first.optionArtwork, first.options.map(title => tracks.find(t => t.title === title)!.artwork));
  assert.deepEqual(first.optionArtists, first.options.map(title => tracks.find(t => t.title === title)!.artist));
  const manifest = engine.snapshot(g, p.uid).audio;
  assert.equal(manifest.length, 10);
  assert.deepEqual(Object.keys(manifest[0]).sort(), ['source', 'url']);
  for (let i = 0; i < 10; i++) {
    if (i === 0) engine.loaded(g, p.uid, i);
    assert.equal(g.phase, 'playing');
    if (i === 0) assert.throws(() => engine.answer(g, p.uid, i, 0), /还没开始/);
    now = g.startsAt + 2000;
    engine.answer(g, p.uid, i, g.questions[i].correct);
    assert.equal(g.phase, 'reveal');
    assert.throws(() => engine.answer(g, p.uid, i, 0), /已经结束/);
    assert.equal(g.players[0].score, (i + 1) * 800 + 5 * (i + 1) * (i + 2) - 10 + (i === 9 ? 200 : 0));
    now = g.deadline; engine.tick();
  }
  await engine.persist(g); await engine.persist(g);
  assert.equal(g.phase, 'finished'); assert.equal(g.persisted, true);
  const board = await s.board('classic-v3:global:all', p.uid);
  assert.equal(board.entries.length, 1); assert.equal(board.mine?.score, 8740);
  assert.equal(board.mine?.gameCreatedAt, created);
  assert.equal(board.mine?.setTitle, entry.title);
  assert.deepEqual(board.mine?.rounds, g.questions.map(q => ({title:q.track.title, outcome:'hit', elapsed:2000})));
});
test('rooms synchronize readiness, hide other choices and time out without client submissions', async () => {
  let now = 50000; const engine = new Games(catalog, await store(), () => now);
  const room = await engine.create(p, entry, true);
  const other = { ...p, uid: 'player-two' }; engine.join(room.code!, other);
  assert.throws(() => engine.start(room, p.uid), /所有人/);
  engine.ready(room, p.uid, true); engine.ready(room, other.uid, true);
  assert.throws(() => engine.start(room, other.uid), /房主/); engine.start(room, p.uid);
  engine.loaded(room, p.uid, 0); assert.equal(room.phase, 'loading');
  engine.loaded(room, other.uid, 0); assert.equal(room.phase, 'playing');
  now = room.startsAt + 4000; engine.answer(room, p.uid, 0, room.questions[0].correct);
  assert.equal(engine.snapshot(room, other.uid).players[0].choice, null);
  assert.equal(engine.snapshot(room, other.uid).players[0].score, null);
  now = room.deadline; engine.tick(); assert.equal(room.phase, 'reveal'); assert.equal(room.players[1].score, 0); assert.equal(room.players[1].elapsed, 10000);
  now = room.deadline; engine.tick(); assert.equal(room.index, 1);
  assert.equal(room.phase, 'playing');
  now = room.deadline; engine.tick(); assert.equal(room.phase, 'reveal');
});
test('China day/week boundaries, continuous speed bonus, best score and nickname consistency', async () => {
  assert.deepEqual(periods(Date.parse('2026-11-22T16:00:00Z')), ['all', 'day:2026-11-23', 'week:2026-11-23']);
  assert.equal(points(true, 1000), 900); assert.equal(points(true, 5000), 500); assert.equal(points(true, 9000), 100); assert.equal(points(true, 9999), 0.1);
  assert(points(true, 1200) > points(true, 1300)); assert.equal(points(false, 1), 0);
  const s = await store(); const score = { ...p, gameId: 'one', scope: 'itunes:HK:artist:1', score: 8000, correct: 8, elapsed: 50000, finishedAt: Date.now() };
  await s.saveScores([score]); await s.saveScores([{ ...score, score: 7000 }]);
  await s.saveProfile({ ...p, nickname: '新昵称' });
  const b = await s.board('classic-v2:global:all', p.uid); assert.equal(b.mine?.score, 8000); assert.equal(b.mine?.nickname, '新昵称');
});
test('HTTP and WebSocket: real token checks, two guests join one room, malformed answer rejected', async t => {
  const { app } = await buildApp({ mode: 'local', localSecret: 'test-secret' }, await store(), catalog);
  t.after(() => app.close());
  assert.equal((await app.inject({ url: '/profile' })).statusCode, 401);
  assert.equal((await app.inject({ url: '/profile', headers: { authorization: 'Bearer forged.token' } })).statusCode, 401);
  async function guest(id: string) { return (await app.inject({ method: 'POST', url: '/dev/guest', payload: { deviceId: id } })).json(); }
  const one = await guest('1234567890abcdef'); const two = await guest('abcdef1234567890');
  const auth = { authorization: `Bearer ${one.access_token}` }, auth2 = { authorization: `Bearer ${two.access_token}` };
  const created = await app.inject({ method: 'POST', url: '/games', headers: auth, payload: { selection: entry, room: true } }); assert.equal(created.statusCode, 200);
  const game = created.json();
  const joined = await app.inject({ method: 'POST', url: '/rooms/join', headers: auth2, payload: { code: game.code } }); assert.equal(joined.json().players.length, 2);
  assert.equal((await app.inject({ method: 'POST', url: `/games/${game.id}/answer`, headers: auth, payload: { index: 0, choice: 999 } })).statusCode, 400);
  const address = await app.listen({ port: 0, host: '127.0.0.1' });
  const socket = new WebSocket(address.replace('http', 'ws') + '/live');
  t.after(() => socket.close());
  const snapshot = await new Promise<any>((resolve, reject) => { socket.on('open', () => socket.send(JSON.stringify({ token: two.access_token, gameId: game.id }))); socket.once('message', data => resolve(JSON.parse(data.toString()))); socket.once('error', reject); });
  assert.equal(snapshot.id, game.id); assert.equal(snapshot.players.length, 2);
  socket.close();
});

test('traditional catalog labels become simplified without altering Latin titles', () => {
  assert.equal(simplified('周杰倫 說好的幸福呢 髮如雪'), '周杰伦 说好的幸福呢 发如雪');
  assert.equal(simplified('Love Story (Live)'), 'Love Story (Live)');
});

test('progressive buffer starts with three clips and waits without consuming answer time when it runs out', async () => {
  let now = 100000;
  const engine = new Games(catalog, await store(), () => now);
  const game = await engine.create(p, entry, false);
  engine.loaded(game, p.uid, 0, 3);
  assert.equal(game.phase, 'playing');
  for (let i = 0; i < 3; i++) {
    now = game.startsAt + 1000;
    engine.answer(game, p.uid, i, game.questions[i].correct);
    now = game.deadline; engine.tick();
  }
  assert.equal(game.index, 3); assert.equal(game.phase, 'loading');
  now += 20000;
  engine.tick(); assert.equal(game.phase, 'loading');
  engine.loaded(game, p.uid, 2, 6);
  assert.equal(game.phase, 'playing'); assert.equal(game.deadline - game.startsAt, 10000);
  assert(game.startsAt > now);
  engine.loaded(game, p.uid, 0, 3); assert.equal(game.players[0].buffered, 6);
});

test('short albums play every available song and finish on their own board', async () => {
  for (const count of [4, 6, 9, 10]) {
    let now = 100000;
    const s = await store();
    const album = { ...entry, kind: 'album' as const };
    const albumCatalog: MusicCatalog = { ...catalog, async tracks() { return { entry: album, tracks: tracks.slice(0, count) }; } };
    const engine = new Games(albumCatalog, s, () => now);
    const game = await engine.create(p, album, false);
    assert.equal(game.questions.length, count);
    assert.equal(new Set(game.questions.map(q => q.track.id)).size, count);
    engine.loaded(game, p.uid, 0, count);
    for (let i = 0; i < count; i++) {
      assert.equal(game.index, i);
      now = game.startsAt + 1500;
      engine.answer(game, p.uid, i, game.questions[i].correct);
      now = game.deadline; engine.tick();
    }
    assert.equal(game.phase, 'finished');
    await engine.persist(game);
    const board = await s.board('classic-v3:itunes:HK:album:1:all', p.uid);
    assert.equal(board.mine?.questions, count);
    assert.equal(board.mine?.score, 850 * count + 5 * count * (count + 1) - 10 + (count === 10 ? 200 : 0));
    const global = await s.board('classic-v3:global:all', p.uid);
    assert.equal(global.mine !== null, count === 10);
  }
  assert.throws(() => makeQuestions(tracks.slice(0, 3), true), /不足/);
});

test('snippet room waits for everyone and accepts skips without publishing a leaderboard', async () => {
  let now = 100000;
  const s = await store();
  const engine = new Games(catalog, s, () => now);
  const g = await engine.create(p, entry, true, 'snippet', 2);
  const other = { ...p, uid: 'listener-two' };
  engine.join(g.code!, other);
  for (const member of g.players) engine.ready(g, member.uid, true);
  engine.start(g, p.uid);
  for (const member of g.players) engine.loaded(g, member.uid, 0);
  for (let i = 0; i < g.questions.length; i++) {
    now = g.startsAt + 1500;
    engine.answer(g, p.uid, i, -1);
    now += 60000;
    engine.tick();
    assert.equal(g.phase, 'playing');
    assert.equal(engine.snapshot(g, other.uid).question?.correct, undefined);
    engine.answer(g, other.uid, i, g.questions[i].correct);
    assert.equal(g.phase, 'reveal');
    now = g.deadline;
    engine.tick();
  }
  await engine.persist(g);
  assert.deepEqual(engine.snapshot(g, p.uid).results?.map(player => player.score), [10000, 0]);
  const board = await s.board('snippet-v1-2:global:all', other.uid);
  assert.equal(board.mine, null);
  assert.ok(g.rounds?.[other.uid].every(r => r.outcome === 'hit' && r.elapsed === 61500));
  assert.ok(g.rounds?.[p.uid].every(r => r.outcome === 'skip' && r.elapsed === 1500));
  assert.equal((await s.board('classic-v2:global:all', other.uid)).mine, null);
  assert.equal((await s.board('snippet-v1-3:global:all', other.uid)).mine, null);
});

test('fractional awards survive misses and timeouts; the next hit restarts the streak', async () => {
  let now = 100000;
  const engine = new Games(catalog, await store(), () => now);
  const g = await engine.create(p, entry, false);
  engine.loaded(g, p.uid, 0);
  for (const [index, outcome] of ['hit', 'hit', 'miss', 'hit', 'timeout', 'hit'].entries()) {
    now = g.startsAt + 1234;
    const answer = g.questions[index].correct;
    if (outcome === 'timeout') {
      now = g.deadline;
      assert.throws(() => engine.answer(g, p.uid, index, answer), /时间到了/);
      engine.tick();
    } else {
      engine.answer(g, p.uid, index, outcome === 'hit' ? answer : (answer + 1) % 4);
    }
    const me = engine.snapshot(g, p.uid).players[0];
    if (outcome === 'timeout') {
      assert.equal(me.choice, null);
      assert.equal(me.correct, 3);
      assert.equal(me.streak, 0);
    }
    assert.equal(me.award?.base, outcome === 'hit' ? 876.6 : 0);
    assert.equal(me.award?.combo, [0, 20, 0, 0, 0, 0][index]);
    assert.equal(me.score, [876.6, 1773.2, 1773.2, 2649.8, 2649.8, 3526.4][index]);
    now = g.deadline;
    engine.tick();
  }
});

test('instant room: player sees their own score immediately, retry is idempotent and the public board uses tap time', async t => {
  const s = await store();
  const {app, games} = await buildApp({mode:'local',localSecret:'test'},s,catalog);
  t.after(()=>app.close());
  async function guest(deviceId: string) {
    const {access_token} = (await app.inject({method:'POST',url:'/dev/guest',payload:{deviceId}})).json();
    return {authorization:'Bearer '+access_token};
  }
  const a = await guest('instant-listener-a'), b = await guest('instant-listener-b');
  const post = (url:string, headers: typeof a, payload: Record<string,unknown>={}) =>
    app.inject({method:'POST', url, headers, payload});
  const created = (await post('/games',a,{selection:entry,room:true,classicVersion:3,instantFeedback:true})).json();
  const g = games.games.get(created.id)!;
  const route = '/games/'+g.id+'/';
  await post('/rooms/join',b,{code:g.code,classicVersion:3});
  for (const who of [a,b]) await post(route+'ready',who,{ready:true});
  await post(route+'start',a);
  await post(route+'loaded',a,{index:0,buffered:10});
  let view=(await post(route+'loaded',b,{index:0,buffered:10})).json();
  for (let i=0;i<10;i++) {
    const choice=g.questions[i].correct;
    assert.equal(view.question.answerKey,undefined);
    g.startsAt=Date.now()-1800; g.deadline=g.startsAt+10000;
    games.tick();
    assert.equal(g.phase,'playing');
    const tap={index:i,choice,elapsedMs:1234};
    const mine=(await post(route+'answer',a,tap)).json();
    assert.equal(mine.question.answerKey,choice);
    assert.equal(mine.phase,'playing');
    assert.equal(mine.players[0].award.base,876.6);
    assert.equal(mine.players[0].award.combo,i === 0 ? 0 : (i+1)*10);
    assert.equal(mine.players[0].award.perfect,i===9?200:0);
    const other=(await app.inject({url:'/games/'+g.id,headers:b})).json();
    assert.equal(other.question.answerKey,undefined);
    assert.equal(other.players[0].score,null);
    assert.equal(other.players[0].choice,null);
    assert.equal((await post(route+'answer',a,tap)).json().players[0].score,mine.players[0].score);
    if (i===0) {
      assert.equal((await post(route+'answer',b,{...tap,elapsedMs:-1})).statusCode,400);
      assert.equal((await post(route+'answer',b,{...tap,elapsedMs:10000})).statusCode,409);
    }
    await post(route+'answer',b,{index:i,choice:(choice+1)%4,elapsedMs:9999});
    g.deadline=0; games.tick(); view=games.snapshot(g,g.host);
  }
  await games.persist(g);
  assert.equal(view.rounds.length,10);
  assert.ok(view.rounds.every((r: {outcome:string}) => r.outcome==='hit'));
  assert.ok(games.snapshot(g,g.players[1].uid).rounds?.every(r => r.outcome==='miss'));
  const board = (await app.inject({url:'/leaderboard?classicVersion=3&period=all',headers:a})).json();
  assert.equal(board.mine.score,9506);
  const boardPath = '/leaderboard?classicVersion=3&period=all&scope=';
  const scoped = (await app.inject({url:boardPath+'itunes:HK:artist:1&limit=1',headers:b})).json();
  assert.equal(scoped.entries.length, 1);
  assert.equal(scoped.total, 2);
  assert.equal(scoped.mine.rank, 2);
  assert.equal(games.snapshot(g,g.host).standing?.beaten, 1);
  assert.equal(games.snapshot(g,g.players[1].uid).standing?.beaten, 0);
  for (const key of ['itunes:HK:album:1','theme:TW:playlist:quiz-mp3','studio:CN:playlist:arcade','applemusic:CN:playlist:pl.abc','netease:CN:playlist:123']) {
    const res = await app.inject({url:boardPath+key, headers:a});
    assert.equal(res.statusCode,200);
    assert.deepEqual(res.json(),{entries:[],mine:null,total:0});
  }
  assert.equal((await app.inject({url:boardPath+'theme:TW:playlist:*',headers:a})).statusCode,400);
});

test('untimed snippet can stay on one question while connected and expires after clients disappear', async () => {
  const s = new SqliteStore(':memory:');
  let now = 10000;
  try {
    const games = new Games(catalog, s, () => now);
    const g = await games.create(p, entry, false, 'snippet');
    games.loaded(g, p.uid, 0);
    for (let i = 0; i < 3; i++) {
      now += 20 * 60000;
      games.get(g.id, p.uid);
      games.tick();
      assert.equal(g.phase, 'playing');
    }
    now += 30 * 60000;
    games.tick();
    assert.equal(g.phase, 'aborted');
    await games.create(p, entry, false, 'snippet');
  } finally { s.db.close(); }
});

test('late packets only receive the network grace allowance when scoring', async () => {
  const s = new SqliteStore(':memory:');
  let now = 10000;
  try {
    const games = new Games(catalog, s, () => now);
    const g = await games.create(p, entry, false, 'classic', 10, 3, true);
    games.loaded(g, p.uid, 0);
    now = g.startsAt + 10500;
    games.answer(g, p.uid, 0, g.questions[0].correct, 100);
    assert.equal(g.players[0].award?.elapsed, 9000);
    assert.equal(g.players[0].score, 100);
  } finally { s.db.close(); }
});

test('shared clip proposals agree across members, retries and server restarts', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'riff-shared-clips-'));
  const path = join(dir, 'test.sqlite');
  const config = { mode: 'self-hosted' as const };
  let db = new SqliteStore(path);
  let { app } = await buildApp(config, db, catalog);
  t.after(async () => { await app.close(); db.db.close(); await rm(dir, { recursive: true, force: true }); });
  const host = db.issueGuest().access_token, friend = db.issueGuest().access_token, outsider = db.issueGuest().access_token;
  const headers = (token: string) => ({ authorization: 'Bearer ' + token });
  const create = async (token: string, options: object) => {
    const res = await app.inject({ method: 'POST', url: '/games', headers: headers(token), payload: { selection: entry, ...options } });
    assert.equal(res.statusCode, 200);
    return res.json();
  };
  const joinRoom = (token: string, code: string, options: object) => app.inject({
    method: 'POST', url: '/rooms/join', headers: headers(token), payload: { code, ...options },
  });
  const claim = (id: string, token: string, index: number, startMs: number) => app.inject({
    method: 'PUT', url: '/games/' + id + '/clips/' + index, headers: headers(token), payload: { startMs },
  });

  // Start with a room written before the clip table existed, then run the schema upgrade.
  const old = await create(outsider, { room: true });
  assert.ok(!('sharedClips' in old));
  await app.close();
  db.db.exec('DROP TABLE room_clip_starts');
  db.db.close();
  db = new SqliteStore(path);
  ({ app } = await buildApp(config, db, catalog));
  const legacyGuest = db.issueGuest().access_token;
  const oldJoined = await joinRoom(legacyGuest, old.code, {});
  assert.equal(oldJoined.statusCode, 200);
  assert.ok(!('sharedClips' in oldJoined.json()));
  assert.equal((await claim(old.id, outsider, 0, 0)).statusCode, 409);

  const soloGuest = db.issueGuest().access_token;
  const solo = await create(soloGuest, { sharedClips: true });
  assert.ok(!('sharedClips' in solo));
  assert.equal((await claim(solo.id, soloGuest, 0, 0)).statusCode, 409);
  const shared = await create(host, { room: true, sharedClips: true, mode: 'snippet' });
  assert.equal(shared.sharedClips, true);
  const unsupported = await joinRoom(friend, shared.code, { supportsSnippet: true });
  assert.equal(unsupported.statusCode, 409);
  assert.match(unsupported.json().message, /更新/);
  const joined = await joinRoom(friend, shared.code, { supportsSnippet: true, supportsSharedClips: true });
  assert.equal(joined.statusCode, 200);
  assert.equal(joined.json().sharedClips, true);

  assert.equal((await claim(shared.id, 'invalid', 0, 0)).statusCode, 401);
  assert.equal((await claim(shared.id, outsider, 0, 123)).statusCode, 403);
  assert.equal((await claim(shared.id, host, shared.audio.length, 0)).statusCode, 404);
  assert.equal((await claim(shared.id, host, -1, 0)).statusCode, 400);
  assert.equal((await claim(shared.id, host, 0, 1.5)).statusCode, 400);
  assert.equal((await claim(shared.id, host, 0, -1)).statusCode, 400);
  assert.deepEqual((await claim(shared.id, friend, 0, 0)).json(), { startMs: 0 });
  assert.deepEqual((await claim(shared.id, host, 0, 900)).json(), { startMs: 0 });
  const [first, second] = await Promise.all([claim(shared.id, host, 3, 3188), claim(shared.id, friend, 3, 3191)]);
  assert.equal(first.statusCode, 200);
  assert.equal(second.statusCode, 200);
  const winner = first.json().startMs;
  assert.ok([3188, 3191].includes(winner));
  assert.deepEqual(second.json(), { startMs: winner });

  await app.close();
  db.db.close();
  db = new SqliteStore(path);
  ({ app } = await buildApp(config, db, catalog));
  const restored = await app.inject({ url: '/games/' + shared.id, headers: headers(host) });
  assert.equal(restored.json().sharedClips, true);
  assert.equal(restored.json().question, null);
  assert.deepEqual((await claim(shared.id, friend, 3, 999)).json(), { startMs: winner });
  assert.deepEqual((await claim(shared.id, host, 1, 710)).json(), { startMs: 710 });
});

test('automatic replacement synchronizes two players, rejects stale audio and restores the room', async t => {
  const db = new SqliteStore(':memory:');
  const pool = tracks.map(track => ({ ...track, previewUrl: 'https://example.net/' + track.id }));
  const { app, games } = await buildApp({ mode: 'self-hosted' }, db, {
    ...catalog, async tracks() { return { entry, tracks: pool }; },
  });
  t.after(async () => { await app.close(); db.db.close(); });
  const a = db.issueGuest(), b = db.issueGuest();
  const send = async (url: string, guest: typeof a, payload: object, method: 'PUT' | 'POST' = 'POST') =>
    app.inject({ method, url, headers: { authorization: 'Bearer ' + guest.access_token }, payload });
  const game = (await send('/games', a, { selection: entry, room: true, autoSwap: true, sharedClips: true, classicVersion: 3 })).json();
  const g = games.get(game.id, a.sub);
  const path = '/games/' + g.id + '/';
  assert.equal((await send('/rooms/join', b, { code: g.code, classicVersion: 3, supportsSharedClips: true })).statusCode, 409);
  assert.equal((await send('/rooms/join', b, { code: g.code, classicVersion: 3, supportsSharedClips: true, autoSwap: true })).statusCode, 200);
  for (const guest of [a, b]) await send(path+'ready', guest, { ready: true });
  await send(path+'start', a, {});
  for (const guest of [a, b]) await send(path+'loaded', guest, { index: 0, buffered: 3, audioRevision: 0 });
  g.startsAt = Date.now() - 500;
  for (const guest of [a, b]) await send(path+'answer', guest, { index: 0, url: g.questions[0].track.previewUrl, choice: g.questions[0].correct });
  const players = g.players.map(p => [p.score, p.correct, p.streak]);
  const before = g.questions.map(q => q.track.previewUrl);
  await send(path+'clips/1', a, { startMs: 100, url: before[1] }, 'PUT');
  const reports = await Promise.all([a, b].map(guest => send(path+'replace-audio', guest, { index: 1, url: before[1] })));
  const next = reports[0].json();
  assert.deepEqual(next.audio, reports[1].json().audio);
  assert.equal(g.swap!.revision, 1);
  assert.ok(!before.includes(next.audio[1].url));
  assert.equal(g.questions[1].options[g.questions[1].correct], g.questions[1].track.title);
  assert.deepEqual(g.players.map(p => [p.score, p.correct, p.streak]), players);
  assert.equal((await send(path+'clips/1', b, { startMs: 999, url: before[1] }, 'PUT')).statusCode, 409);
  assert.equal((await send(path+'clips/1', b, { startMs: 200, url: next.audio[1].url }, 'PUT')).json().startMs, 200);
  assert.equal((await send(path+'clips/1', a, { startMs: 777, url: next.audio[1].url }, 'PUT')).json().startMs, 200);
  await send(path+'loaded', a, { index: 0, buffered: 10, audioRevision: 0 });
  assert.equal(g.players[0].buffered, 1);
  g.deadline = Date.now()-1; games.tick();
  assert.equal(g.phase, 'loading');
  for (const guest of [a, b]) await send(path+'loaded', guest, { index: 1, buffered: 2, audioRevision: 1 });
  assert.equal(g.phase, 'playing');
  assert.equal((await send(path+'answer', a, { index: 1, choice: 0, url: before[1] })).statusCode, 409);
  g.startsAt = Date.now() - 300;
  await send(path+'answer', a, { index: 1, choice: g.questions[1].correct, url: next.audio[1].url });
  await send(path+'replace-audio', b, { index: 1, url: next.audio[1].url });
  assert.equal(g.swap!.revision, 1); // The peer has already scored on this question.
  const restored = db.restoreRooms(Date.now()).find(r => r.id === g.id)!;
  assert.deepEqual(restored.questions, g.questions);
  assert.deepEqual(restored.swap, g.swap);
});

test('without spare songs a solo game skips failed slots and saves only played rounds', async () => {
  const db = new SqliteStore(':memory:');
  try {
    const pool = tracks.slice(0, 4).map(t => ({...t, previewUrl: 'https://example.net/'+t.id}));
    const album = {...entry, kind: 'album' as const};
    let now = 1000;
    const engine = new Games({async tracks() { return {entry: album, tracks: pool}; }}, db, () => now);
    engine.onChange = g => db.saveRoom(g);
    const g = await engine.create(p, album, false, 'snippet', 3, 3, true, false, true);
    engine.replaceAudio(g,p.uid,1,g.questions[1].track.previewUrl);
    assert.equal(g.questions.length,3);
    engine.loaded(g,p.uid,0,1);
    now = g.startsAt; engine.answer(g,p.uid,0,g.questions[0].correct);
    now = g.deadline; engine.tick();
    while (g.phase === 'loading') engine.replaceAudio(g,p.uid,g.index,g.questions[g.index].track.previewUrl);
    assert.equal(g.phase,'finished');
    await engine.persist(g);
    assert.equal(g.players[0].score,1000);
    assert.equal(g.questions.length,1);
    assert.equal(g.rounds![p.uid].length,1);
    assert.equal(db.restoreRooms(now)[0].questions[0].track.title,g.rounds![p.uid][0].title);
  } finally { db.db.close(); }
});
