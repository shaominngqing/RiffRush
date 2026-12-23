import test from 'node:test';
import assert from 'node:assert/strict';
import { SqliteStore } from '../src/sqlite-store.js';
import { buildApp } from '../src/app.js';
import type { MusicCatalog } from '../src/catalog.js';
import type { Score } from '../src/store-types.js';

test('playlist and time filters rank each player by their best eligible run in UTC+8', async t => {
  const db = new SqliteStore(':memory:');
  const catalog:MusicCatalog={
    async search(term,kind,storefront){return term==='未玩歌手'&&kind==='artist'?[{source:'itunes',id:'123456',kind,storefront,title:term,subtitle:'歌手专场'}]:[];},
    async tracks(){throw new Error('not used');}
  };
  const { app } = await buildApp({mode:'self-hosted',onAdminSetup:()=>{}},db,catalog);
  t.after(async()=>{await app.close();db.db.close();});
  const friday = Date.UTC(2026,10,27,12);
  t.mock.method(Date,'now',()=>friday);
  const me=db.issueGuest(), other=db.issueGuest();
  const theme='theme:TW:playlist:quiz-mp3', netease='netease:CN:playlist:123';
  async function save(id:string,scope:string,score:number,at:number,uid=me.sub,questions=10) {
    const r:Score={uid,nickname:'听友',avatar:0,gameId:id,scope,score,correct:questions,questions,
      elapsed:10000,finishedAt:at,rules:'classic-v3',setTitle:scope===theme?'千禧年华语 MP3':'旧歌单'};
    await db.saveScores([r]);
  }
  await save('sun',theme,8900,Date.UTC(2026,10,22,15,59));
  await save('mon',netease,8100,Date.UTC(2026,10,22,16));
  await save('fri',theme,7400,Date.UTC(2026,10,26,16));
  await save('peer',theme,7800,friday,other.sub);
  await save('short',theme,9999,friday,me.sub,6);
  await save('album','itunes:HK:album:99',8500,friday,me.sub,9);
  const headers={authorization:'Bearer '+me.access_token};
  async function board(scope:string,period:string) {
    const res=await app.inject({url:'/leaderboard?'+new URLSearchParams({classicVersion:'3',scope,period}),headers});
    assert.equal(res.statusCode,200);return res.json();
  }
  for(const [period,best,rank] of [['all',8900,1],['week',8100,1],['day',7400,2]] as const){
    const b=await board('playlist',period);
    assert.equal(b.total,2);assert.equal(b.mine.score,best);assert.equal(b.mine.rank,rank);
  }
  assert.equal((await board(netease,'day')).total,0);
  assert.equal((await board('album','day')).mine.score,8500);
  assert.equal((await board('global','day')).mine.score,7400);
  await db.savePlaylist(me.sub,{source:'netease',storefront:'CN',kind:'playlist',id:'456',title:'私藏歌单',subtitle:'我的收藏'});
  async function entries(term:string,kind:string,token=me.access_token){
    const res=await app.inject({url:'/leaderboard/entries?'+new URLSearchParams({term,kind}),headers:{authorization:'Bearer '+token}});
    assert.equal(res.statusCode,200);return res.json().entries as {id:string;kind:string;title:string}[];
  }
  assert.equal((await entries('旧歌单','playlist')).some(e=>e.id==='123'),true);
  assert.equal((await entries('私藏歌单','global')).some(e=>e.id==='456'),true);
  assert.equal((await entries('私藏歌单','global',other.access_token)).length,0);
  assert.deepEqual(new Set((await entries('','global')).map(e=>e.kind)),new Set(['artist','album','playlist']));
  assert.equal((await entries('千禧','playlist')).filter(e=>e.id==='quiz-mp3').length,1);
  assert.equal((await entries('未玩歌手','artist'))[0]?.id,'123456');
  assert.equal((await entries('许嵩','artist')).some(e=>e.title==='许嵩'),true);
});
