// Development-only: verifies a real six-song album and its persisted leaderboard.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
const base = process.env.RIFFRUSH_TUNNEL_URL ?? 'http://127.0.0.1:8080';
assert(['localhost','127.0.0.1','[::1]'].includes(new URL(base).hostname));
let token;
async function request(path, body, method = body ? 'POST' : 'GET') {
  const r = await fetch(base + path, {method, headers: {'Content-Type':'application/json', ...(token ? {Authorization:`Bearer ${token}`} : {})}, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(30000)});
  const data = await r.json();
  assert(r.ok, `${path}: ${r.status} ${data.message ?? ''}`);
  return data;
}
const auth = await fetch(base + '/auth/guest', {method:'POST'});
assert(auth.ok); token = (await auth.json()).access_token;
await request('/profile', {nickname:'专辑回归'+randomUUID().slice(0,6),avatar:2}, 'PUT');
const selection = {source:'itunes',storefront:'HK',kind:'album',id:'1535791945'};
const detail = await request('/catalog/tracks', selection);
assert.equal(detail.tracks.length, 6); assert.equal(detail.artist.title, '林俊杰');
let game = await request('/games',{selection,room:false});
assert.equal(game.audio.length, 6);
const path = `/games/${game.id}`;
game = await request(path+'/loaded',{index:0,buffered:6});
console.log('PASS real six-song album starts');
for (let i=0;i<6;i++) {
  while (game.index !== i || game.phase !== 'playing') { await delay(200); game=await request(path); }
  await delay(Math.max(0, game.startsAt + 1200 - game.serverNow));
  const track = detail.tracks.find(t => t.previewUrl === game.question.previewUrl);
  assert(track);
  game = await request(path+'/answer',{index:i,choice:game.question.options.indexOf(track.title)});
  assert.equal(game.phase,'reveal');
  console.log(`PASS round ${i+1}/6`);
  while (game.phase === 'reveal') { await delay(300); game = await request(path); }
}
assert.equal(game.phase,'finished');
for (let i=0;!game.persisted && i<30;i++) {await delay(500);game=await request(path);}
assert(game.persisted);
const album=await request('/leaderboard?period=all&scope=itunes:HK:album:1535791945');
assert.equal(album.mine.questions,6); assert.equal(album.mine.correct,6);
assert.equal((await request('/leaderboard?period=all&scope=global')).mine,null);
console.log('PASS six-song finish, score saved on album board, excluded from ten-song global board');
