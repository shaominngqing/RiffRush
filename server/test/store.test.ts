import assert from 'node:assert/strict';
import test from 'node:test';
import type { Game } from '../src/game.js';
import { SqliteStore } from '../src/sqlite-store.js';

test('two results persist atomically and rankings retain the best score and latest name', async () => {
  const s = new SqliteStore(':memory:');
  const a = s.issueGuest(), b = s.issueGuest();
  assert.equal(s.guest(a.access_token), a.sub);
  assert.equal(s.guest(b.sub), undefined);
  const row = {uid:a.sub, nickname:'A', avatar:0, rules:'classic-v3' as const, score:750.1, elapsed:100, finishedAt:10, correct:1, gameId:'one', scope:'artist'};
  await s.saveScores([row, {...row, uid:b.sub, score:750.2, elapsed:200}]);
  await s.saveScores([{ ...row, rounds: undefined }]);
  assert.equal(s.db.prepare('SELECT COUNT(*) AS n FROM score_results').get()?.n,2);
  await s.saveScores([{...row,gameId:'two',score:700}]);
  await s.saveProfile({uid:a.sub,nickname:'新的昵称',avatar:1});
  const board = await s.board('classic-v3:global:all',a.sub);
  assert.equal(board.mine?.rank,2);
  assert.equal(board.mine?.score,750.1);
  assert.equal(board.mine?.nickname,'新的昵称');
  assert.equal(s.db.prepare('SELECT COUNT(*) AS n FROM games').get()?.n,3);
  s.db.close();
});

test('guest keeps one public name; equivalent names cannot claim another player or rank', async t => {
  const s = new SqliteStore(':memory:');
  const { buildApp } = await import('../src/app.js');
  const { app } = await buildApp({ mode: 'self-hosted' }, s);
  t.after(async () => { await app.close(); s.db.close(); });
  async function guest() {
    const { sub, access_token } = (await app.inject({ method:'POST', url:'/auth/guest' })).json();
    return { uid:sub, headers:{authorization:'Bearer '+access_token} };
  }
  const a=await guest(), b=await guest();
  const profile = async (headers:typeof a.headers) => (await app.inject({ url:'/profile', headers })).json();
  const edit = (headers:typeof a.headers, nickname:string, avatar=1) => app.inject({ method:'PUT', url:'/profile', headers, payload:{nickname,avatar} });
  const first=await profile(a.headers), second=await profile(b.headers);
  assert.match(first.nickname,/^[\p{Script=Han}]+$/u);
  assert.notEqual(first.nickname,second.nickname);
  assert.deepEqual(await profile(a.headers),first);
  await s.saveScores([{...first, gameId:'test', scope:'artist', rules:'classic-v3', score:987, correct:1, elapsed:100, finishedAt:Date.now()}]);
  assert.equal((await edit(a.headers, first.nickname, 24)).statusCode,400);
  const saved=await edit(a.headers,'  ＤＪ晚风  ',23);
  assert.equal((await profile(a.headers)).avatar,23);
  assert.ok(first.joinedAt > 0);
  assert.deepEqual(saved.json(), await profile(a.headers));
  assert.equal((await profile(a.headers)).joinedAt, first.joinedAt);
  assert.equal(saved.json().nickname,'DJ晚风');
  const conflict=await edit(b.headers,'dj晚风');
  assert.equal(conflict.statusCode,409);
  assert.deepEqual(await profile(b.headers),second);
  const alternatives=conflict.json().suggestions;
  assert.equal(new Set(alternatives).size,3);
  assert.equal((await edit(b.headers,alternatives[0])).statusCode,200);
  assert.equal((await edit(a.headers,'DJ晚风')).statusCode,200);
  const board=(await app.inject({url:'/leaderboard?period=all&classicVersion=3',headers:b.headers})).json();
  assert.equal(board.mine,null);
  assert.deepEqual(board.entries.map((p:typeof first)=>[p.uid,p.nickname]),[[a.uid,'DJ晚风']]);
});

test('popular artists count completed rooms once, combine storefronts and break ties by recency', () => {
  const store = new SqliteStore(':memory:');
  try {
    assert.deepEqual(store.popularArtists(), []);
    const add = (room: string, artist: string, at: number, phase: Game['phase']='finished',
      kind: 'artist' | 'album'='artist', storefront: 'HK' | 'TW'='HK') =>
      store.saveRoom({ id:room, code:null, host:'a', phase, changedAt:at,
        entry:{id:artist,title:artist,subtitle:'',kind,storefront,source:'itunes'}, players:[], questions:[],
        index:0, startsAt:0, deadline:0, persisted:true, saveError:false, mode:'classic', clipSeconds:10 });
    add('a','1',1); add('b','1',2,'finished','artist','TW');
    add('c','2',3); add('c','2',3); add('d','3',4); add('e','4',5);
    add('f','2',8,'aborted'); add('g','2',9,'playing'); add('h','5',10,'finished','album');
    assert.deepEqual(store.popularArtists().map(a=>[a.id,a.storefront]), [['1','TW'],['4','HK'],['3','HK']]);
  } finally { store.db.close(); }
});

test('all-time artist and album charts each rank a player once across different sets', async () => {
  const s = new SqliteStore(':memory:');
  try {
    const a = s.issueGuest(), b = s.issueGuest();
    const base = {nickname:'test',avatar:0,correct:8,elapsed:20000,finishedAt:100,rules:'classic-v3' as const};
    await s.saveScores([
      {...base,uid:a.sub,gameId:'a1',scope:'itunes:HK:artist:1',score:800},
      {...base,uid:b.sub,gameId:'b1',scope:'itunes:US:artist:2',score:820},
      {...base,uid:a.sub,gameId:'a2',scope:'itunes:HK:artist:3',score:830},
      {...base,uid:b.sub,gameId:'b2',scope:'itunes:HK:album:4',score:999,questions:6},
      {...base,uid:b.sub,gameId:'b3',scope:'itunes:HK:album:4',score:1000,rules:'snippet-v1-3'},
    ]);
    const artist = await s.board('classic-v3:artist:all',a.sub);
    assert.deepEqual(artist.entries.map(e=>e.score),[830,820]);
    assert.equal((await s.board('classic-v3:album:all',b.sub)).mine?.score,999);
    assert.equal((await s.board('classic-v3:global:all',b.sub)).mine?.score,820);
    assert.equal(s.db.prepare("SELECT COUNT(*) AS n FROM leaderboard WHERE board LIKE 'snippet%'").get()?.n,0);
  } finally { s.db.close(); }
});

test('entry standings compare the finished attempt to other personal bests and survive retries', async t => {
  const s = new SqliteStore(':memory:'); t.after(()=>s.db.close());
  const scope = 'theme:TW:playlist:quiz-mp3', key = 'classic-v3:'+scope+':all';
  const base = {scope,questions:10,nickname:'player',avatar:0,rules:'classic-v3' as const,elapsed:100,correct:10,finishedAt:100};
  const save=(gameId:string, rows:[string,number][], extra={})=>s.saveScores(rows.map(([uid,score])=>({...base,gameId,uid,score,...extra})));
  await save('initial',[['a',8120],['b',8000],['c',7000]]);
  assert.deepEqual(s.standing('initial','a'),{previousScore:null,previousRank:null,rank:1,opponents:2,beaten:2,personalBest:true});
  await save('multi',[['a',7508],['b',8460]]);
  const original = {previousScore:8120,previousRank:1,rank:2,opponents:2,beaten:1,personalBest:false};
  assert.deepEqual(s.standing('multi','a'),original);
  assert.deepEqual(s.standing('multi','b'),{previousScore:8000,previousRank:2,rank:1,opponents:2,beaten:2,personalBest:true});
  assert.equal((await s.board(key,'a',1,1)).entries[0].uid,'a');
  assert.equal((await s.board(key,'a')).mine?.score,8120);
  await save('tie',[['a',8460]],{elapsed:90});
  assert.equal(s.standing('tie','a')?.beaten,1);
  await save('equal-faster',[['a',8460]],{elapsed:80});
  assert.equal(s.standing('equal-faster','a')?.personalBest,true);
  await save('multi',[['a',7508],['b',8460]]);
  assert.deepEqual(s.standing('multi','a'),original);
  await save('other',[['a',9999]],{scope:'theme:TW:playlist:other'});
  await save('short',[['a',9999]],{questions:5});
  await save('free',[['a',9999]],{rules:'snippet-v1-3'});
  assert.equal((await s.board(key,'a')).mine?.score,8460);
  assert.equal((await s.board(key,'a')).total,3);
  assert.deepEqual(await s.board(key,'guest',50,50),{total:3,entries:[],mine:null});
  assert.equal(s.standing('short','a'),undefined);
  assert.equal(s.standing('free','a'),undefined);
});
