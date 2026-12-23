// Run only against a development environment. Creates two labelled test guests
// and completes a real ten-question room; its scores remain on the dev board.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import WebSocket from 'ws';

const base = process.env.RIFFRUSH_TUNNEL_URL ?? 'http://127.0.0.1:8080';
assert(['localhost','127.0.0.1','[::1]'].includes(new URL(base).hostname));
async function request(path, token, body, method = body ? 'POST' : 'GET') {
  const res = await fetch(base + path, {
    method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(60000),
  });
  const data = await res.json();
  assert(res.ok, `${method} ${path}: ${res.status} ${data.message ?? ''}`);
  return data;
}
const health = await request('/health');
assert.equal(health.mode, 'self-hosted');
assert.equal((await fetch(base + '/dev/guest', { method: 'POST' })).status, 404);
assert.equal((await fetch(base + '/profile')).status, 401);
console.log('PASS self-hosted health and access controls');

const runLabel = randomUUID().slice(0, 6);
const guests = [];
for (const label of ['A', 'B']) {
  const res = await fetch(base + '/auth/guest', {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'x-device-id': randomUUID() }, body: '{}',
    signal: AbortSignal.timeout(20000),
  });
  assert(res.ok, 'Anonymous login failed');
  const session = await res.json();
  assert.ok((await request('/profile', session.access_token)).nickname);
  assert.equal((await request('/leaderboard?period=all&scope=global', session.access_token)).mine, null);
  const profile = await request('/profile', session.access_token, { nickname: `房间联调${runLabel}${label}`, avatar: label === 'A' ? 0 : 1 }, 'PUT');
  const saved = await request('/profile', session.access_token);
  assert.equal(saved.nickname, profile.nickname);
  assert.ok(saved.joinedAt > 0);
  assert.deepEqual(saved, profile);
  guests.push({ token: session.access_token, uid: profile.uid });
}
if (process.env.RIFFRUSH_TEST_SESSION) {
  const { writeFile } = await import('node:fs/promises');
  await writeFile(process.env.RIFFRUSH_TEST_SESSION, JSON.stringify(guests), { mode: 0o600 });
}
console.log('PASS two anonymous identities and persistent profiles');
const [a, b] = guests;
const selection = { source: 'itunes', storefront: 'HK', kind: 'artist', id: '300117743' };
const catalog = await request('/catalog/tracks', null, selection);
assert(catalog.tracks.length >= 10);
let game = await request('/games', a.token, { selection, room: true });
const gamePath = `/games/${game.id}`;
assert.equal((await request('/rooms/join', b.token, { code: game.code })).id, game.id);
const clients = await Promise.all(guests.map(async guest => {
  const socket = new WebSocket(base.replace(/^http/, 'ws') + '/live');
  const states = [];
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error('WebSocket snapshot timed out')), 15000);
    socket.on('open', () => socket.send(JSON.stringify({token:guest.token, gameId:game.id})));
    socket.on('message', raw => {
      const state = JSON.parse(raw.toString());
      if (state.id === game.id) { states.push(state.phase); clearTimeout(timeout); resolve(); }
    });
    socket.once('error', reject);
  });
  return {socket,states};
}));
await request(gamePath + '/ready', a.token, { ready: true });
await request(gamePath + '/ready', b.token, { ready: true });
await request(gamePath + '/start', a.token, {});
console.log('PASS real iTunes catalog, room join, readiness, WebSocket');

for (let index = 0; index < 10; index++) {
  game = await request(gamePath, a.token);
  assert.equal(game.phase, [0, 3].includes(index) ? 'loading' : 'playing');
  assert.equal(game.index, index);
  assert.equal(game.question.options.length, 4);
  assert.equal(game.question.correct, undefined);
  if (index === 0) {
    assert.equal(game.audio.length, 10);
    assert.deepEqual(Object.keys(game.audio[0]).sort(), ['source', 'url']);
    await request(gamePath + '/loaded', a.token, { index, buffered: 3 });
    game = await request(gamePath + '/loaded', b.token, { index, buffered: 3 });
  }
  if (index === 3) {
    await delay(1500);
    game = await request(gamePath, a.token);
    assert.equal(game.phase, 'loading');
    await request(gamePath + '/loaded', a.token, { index, buffered: 10 });
    game = await request(gamePath + '/loaded', b.token, { index, buffered: 10 });
    assert.equal(game.deadline - game.startsAt, 10000);
    console.log('PASS buffer underrun waits without consuming answer time');
  }
  await delay(Math.max(0, game.startsAt - game.serverNow) + 250);
  await request(gamePath + '/answer', a.token, { index, choice: 0 });
  const hidden = await request(gamePath, b.token);
  assert.equal(hidden.players.find(p => p.uid === a.uid).choice, null);
  game = await request(gamePath + '/answer', b.token, { index, choice: 1 });
  assert.equal(game.phase, 'reveal');
  await delay(Math.max(0, game.deadline - game.serverNow) + 300);
  console.log(`PASS round ${index + 1}/10`);
}
game = await request(gamePath + '/save', a.token, {});
assert.equal(game.phase, 'finished');
assert.equal(game.persisted, true);
for (const period of ['day', 'week', 'all']) {
  for (const scope of ['global', 'itunes:HK:artist:300117743']) {
    const board = await request(`/leaderboard?period=${period}&scope=${encodeURIComponent(scope)}`, a.token);
    assert.equal(board.mine.gameId, game.id);
    assert.equal(board.mine.score, game.results.find(p => p.uid === a.uid).score);
    assert(board.mine.rank >= 1);
    for (let i = 1; i < board.entries.length; i++) {
      const previous = board.entries[i - 1], current = board.entries[i];
      const order = current.score - previous.score || previous.elapsed - current.elapsed || previous.finishedAt - current.finishedAt || previous.uid.localeCompare(current.uid);
      assert(order <= 0, 'Leaderboard rows must follow score/time ordering');
    }
    const visible = board.entries.find(p => p.uid === a.uid);
    if (visible) assert.equal(visible.rank, board.mine.rank, 'Visible rank must match personal rank');
  }
}
const other = await request(gamePath, b.token);
assert.deepEqual(other.results, game.results);
for (const guest of guests) {
  const board = await request('/leaderboard?period=all&scope=global', guest.token);
  assert.equal(board.mine.score, game.results.find(p => p.uid === guest.uid).score);
}
for (const {socket,states} of clients) {
  assert(states.includes('playing') && states.includes('reveal') && states.includes('finished'));
  socket.close();
}
console.log(JSON.stringify({ result: 'PASS', rounds: 10, players: 2, websocketSnapshots: clients.map(c=>c.states.length), persisted: game.persisted, scores: game.results.map(p => p.score) }));
