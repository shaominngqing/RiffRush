import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { CatalogEntry } from '../src/catalog.js';
import type { Game } from '../src/game.js';
import { LocalStore, type Score } from '../src/store.js';
import { SqliteStore } from '../src/sqlite-store.js';

const entry: CatalogEntry = { source: 'netease', storefront: 'CN', kind: 'playlist', id: '123',
  title: '旧歌单', subtitle: '创建者', artwork: 'https://example.org/cover',
  trackCount: 28, playableCount: 4, recognizedCount: 18, personalPlayback: false,
  tags: ['原声', '华语'], artists: [], artistPortraits: [{name:'甲',artwork:'a'},{name:'乙',artwork:'b'}] };
const profile = { uid: 'p', nickname: '旧昵称', avatar: 3, joinedAt: 1500 };
const score: Score = { ...profile, gameId:'finished', scope:'itunes:HK:artist:9', rules:'classic-v3',
  questions:10, score:810.4, correct:2, elapsed:1896, finishedAt:2000, gameCreatedAt:1000, setTitle:'旧挑战',
  rounds:[{title:'歌乙',outcome:'miss',elapsed:762},{title:'歌甲',outcome:'hit',elapsed:1134}] };
const room: Game = { id:'live', entry, host:'p', code:null, phase:'playing', createdAt:200, changedAt:300,
  index:0, startsAt:1600, deadline:12000, persisted:false, saveError:false, mode:'classic', instantFeedback:true,
  classicVersion:3, clipSeconds:10, rounds:{ p:[{title:'曲1',outcome:'skip',elapsed:44}], q:[] },
  players:[
    {...profile, ready:true, loaded:true, answered:true, buffered:4, streak:1, score:810.4, correct:1,
      elapsed:314, correctElapsed:314, choice:1, award:{elapsed:314,base:968.6,combo:10,perfect:0}},
    {uid:'q',nickname:'队友',avatar:4,ready:false,loaded:false,answered:false,buffered:0,
      score:0,correct:0,elapsed:0,correctElapsed:0,choice:null},
  ], questions:[{ track:{id:'11',source:'itunes',title:'A',artist:'B',artwork:'cover',previewUrl:'url'},
    options:['C','A','D','B'],correct:1 }] };

test('legacy SQLite upgrades rooms, imports, results and leaderboard snapshots atomically and resumes the guest token', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'riff-legacy-sql-'));
  t.after(() => rm(dir, { recursive:true, force:true }));
  const path=join(dir,'legacy.sqlite'), db=new DatabaseSync(path);
  db.exec(`CREATE TABLE profiles(uid TEXT PRIMARY KEY,nickname_key TEXT,doc TEXT);
    CREATE TABLE sessions(digest TEXT PRIMARY KEY,uid TEXT);
    CREATE TABLE games(gameId TEXT,uid TEXT,doc TEXT);
    CREATE TABLE rooms(id TEXT PRIMARY KEY,doc TEXT);
    CREATE TABLE leaderboard(board TEXT,uid TEXT,doc TEXT);
    CREATE TABLE playlist_imports(uid TEXT,id TEXT,doc TEXT,published INTEGER,updatedAt INTEGER);`);
  db.prepare('INSERT INTO profiles VALUES (?,?,?)').run('p',profile.nickname,JSON.stringify(profile));
  db.prepare('INSERT INTO sessions VALUES (?,?)').run(createHash('sha256').update('old-token').digest('hex'),'p');
  db.prepare('INSERT INTO rooms VALUES (?,?)').run(room.id,JSON.stringify(room));
  db.prepare('INSERT INTO games VALUES (?,?,?)').run(score.gameId,'p',JSON.stringify(score));
  const board='classic-v3:global:all';
  // The older score on a board can differ from a subsequently retried per-game result.
  db.prepare('INSERT INTO leaderboard VALUES (?,?,?)').run(board,'p',JSON.stringify({...score,score:821.7,board}));
  db.prepare('INSERT INTO playlist_imports VALUES (?,?,?,?,?)').run('p',entry.id,JSON.stringify(entry),1,3000);
  db.close();
  for (let i=0;i<2;i++) {
    const store=new SqliteStore(path);
    try {
      assert.equal(store.guest('old-token'),'p');
      assert.deepEqual(await store.profile('p'),profile);
      assert.deepEqual(store.restoreRooms(10000),[room]);
      assert.deepEqual(store.playlists('p'),[{...entry,published:true}]);
      assert.deepEqual((await store.board(board,'p')).mine,{...score,score:821.7,board,rank:1});
      assert.equal(store.db.prepare('SELECT COUNT(*) AS n FROM score_results').get()!.n,2);
      assert.deepEqual(store.db.prepare('PRAGMA foreign_key_check').all(),[]);
      for (const name of ['rooms','games','leaderboard','profiles','playlist_imports']) {
        assert.equal(store.db.prepare('PRAGMA table_info('+name+')').all().some(c=>c.name==='doc'),false);
      }
    } finally { store.db.close(); }
  }
});

test('a failed SQLite migration leaves the original schema and its data for a corrected retry', async t => {
  const dir=await mkdtemp(join(tmpdir(),'riff-migration-rollback-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const path=join(dir,'broken.sqlite'), db=new DatabaseSync(path);
  db.exec('CREATE TABLE profiles(uid TEXT PRIMARY KEY, nickname_key TEXT, doc TEXT)');
  db.prepare('INSERT INTO profiles VALUES (?,?,?)').run('p','p','{broken');
  db.close();
  assert.throws(()=>new SqliteStore(path));
  const old=new DatabaseSync(path);
  assert.equal(old.prepare('SELECT doc FROM profiles').get()!.doc,'{broken');
  old.prepare('UPDATE profiles SET doc=?').run(JSON.stringify(profile));
  old.close();
  const migrated=new SqliteStore(path);
  try { assert.deepEqual(await migrated.profile('p'),profile); } finally { migrated.db.close(); }
});

test('an old local JSON path imports board-only records and imports once without rewriting the source', async t => {
  const dir=await mkdtemp(join(tmpdir(),'riff-local-migration-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const path=join(dir,'scores.json'), board='classic-v3:global:all';
  const artist: CatalogEntry={source:'itunes',id:'9',kind:'artist',storefront:'HK',title:'歌手',subtitle:'专场'};
  const contents=JSON.stringify({profiles:{p:profile},boards:{p:{...score,board}},
    imports:{p:{uid:'p',entry,updatedAt:123}},artistGames:{old:{entry:artist,finishedAt:1234}}});
  await writeFile(path,contents);
  const store=new LocalStore(path);
  await store.load();
  try {
    assert.deepEqual(store.popularArtists(),[artist]);
    assert.deepEqual((await store.board(board,'p')).mine,{...score,board,rank:1});
    assert.deepEqual(store.playlists('p'),[{...entry,published:false}]);
    await store.saveProfile({...profile,nickname:'迁移后昵称'});
  } finally {store.db.close();}
  const restored=new LocalStore(join(dir,'scores.sqlite'),path);
  await restored.load();
  try {
    assert.equal((await restored.profile('p')).nickname,'迁移后昵称');
    assert.equal((await restored.board(board,'p')).mine?.nickname,'迁移后昵称');
    const guest=await restored.profile('hmac-new');
    assert.equal(guest.uid,'hmac-new');
    assert.deepEqual(await restored.profile('hmac-new'),guest);
    assert.equal(await readFile(path,'utf8'),contents);
  } finally {restored.db.close();}
});

test('opening an already imported playlist fills its rows without republishing or reordering imports', async t => {
  const store = new SqliteStore(':memory:');
  t.after(() => store.db.close());
  let now = 100;
  t.mock.method(Date, 'now', () => now);
  await store.savePlaylist('owner', entry, true);
  now = 200;
  await store.savePlaylist('owner', { ...entry, id:'124' });
  const detail = {entry:{ ...entry, title:'更新名称' },tracks:[],listing:[{id:'5',title:'新曲',artist:'艺人'}]};
  now = 300;
  store.refreshPlaylist('stranger', detail);
  assert.deepEqual(store.playlists('stranger'), []);
  store.refreshPlaylist('owner', detail);
  assert.deepEqual(store.playlists('owner').map(e=>[e.id,e.title,e.published]),
    [['124',entry.title,false],['123',detail.entry.title,true]]);
  assert.equal(store.db.prepare('SELECT updatedAt FROM playlist_imports WHERE uid=? AND id=?').get('owner','123')?.updatedAt,100);
  assert.equal(store.db.prepare('SELECT title FROM playlist_import_tracks WHERE uid=? AND playlist_id=?').get('owner','123')?.title,'新曲');
  await store.savePlaylist('owner', detail.entry, undefined, detail);
  assert.equal(store.playlists('owner')[0].id,'123');
});

test('upgrading restores each playlist best from eligible runs, including a run outside the global board', async t => {
  const dir = await mkdtemp(join(tmpdir(), 'riff-playlist-ranks-'));
  t.after(() => rm(dir, {recursive: true, force: true}));
  const path = join(dir, 'users.sqlite');
  const scope = 'theme:TW:playlist:quiz-mp3';
  const key = 'classic-v3:' + scope + ':all';
  const old = new SqliteStore(path);
  try {
    await old.saveScores([
      {...score, gameId:'playlist-early', scope, score:7508},
      {...score, gameId:'playlist-best', scope, score:8120},
      {...score, gameId:'other-set', score:9500},
      {...score, gameId:'short', scope, questions:5, score:9800},
      {...score, gameId:'snippet', scope, rules:'snippet-v1-3', score:9900},
    ]);
    old.db.exec("DELETE FROM leaderboard WHERE board LIKE 'classic-v3:theme:%'; DELETE FROM run_standings; DELETE FROM local_store_migrations WHERE name='entry-playlist-rankings-v1'");
  } finally { old.db.close(); }
  for (let i = 0; i < 2; i++) {
    const store = new SqliteStore(path);
    try {
      assert.equal((await store.board(key, score.uid)).mine?.gameId, 'playlist-best');
      assert.equal((await store.board('classic-v3:global:all', score.uid)).mine?.gameId, 'other-set');
      assert.equal(store.standing('playlist-best', score.uid), undefined);
    } finally { store.db.close(); }
  }
});
