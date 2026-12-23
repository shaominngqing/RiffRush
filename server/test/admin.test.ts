import assert from 'node:assert/strict';
import test from 'node:test';
import { buildApp } from '../src/app.js';
import { SqliteStore } from '../src/sqlite-store.js';

test('admin setup belongs to the server operator, and password changes and logout revoke sessions', async (t) => {
  const store = new SqliteStore(':memory:');
  let setup = '';
  const { app } = await buildApp(
    {
      mode: 'self-hosted',
      onAdminSetup: (token) => {
        setup = token;
      },
    },
    store,
  );
  t.after(async () => {
    await app.close();
    store.db.close();
  });
  const guest = store.issueGuest();
  const url = '/admin/data/users/' + guest.sub;
  const guestHeaders = { authorization: 'Bearer ' + guest.access_token };
  assert.equal((await app.inject({ url, headers: guestHeaders })).statusCode, 401);
  assert.equal(
    (await app.inject({ url, method: 'PUT', headers: guestHeaders, payload: { nickname: '未授权', avatar: 2 } }))
      .statusCode,
    401,
  );
  const password = 'initial password';
  const change = { url: '/admin/setup', method: 'POST' as const };
  assert.equal((await app.inject({ ...change, payload: { token: 'wrong', password } })).statusCode, 403);
  const initial = await app.inject({
    ...change,
    payload: { token: setup, password },
    headers: { 'x-forwarded-proto': 'https' },
  });
  assert.equal(initial.statusCode, 200);
  assert.match(String(initial.headers['set-cookie']), /HttpOnly; SameSite=Strict; Max-Age=28800; Secure/);
  assert.equal((await app.inject({ ...change, payload: { token: setup, password } })).statusCode, 403);
  const cookie = String(initial.headers['set-cookie']).split(';')[0];
  const login = await app.inject({ url: '/admin/login', method: 'POST', payload: { password } });
  const second = String(login.headers['set-cookie']).split(';')[0];
  const updated = await app.inject({
    url,
    method: 'PUT',
    headers: { cookie },
    payload: { nickname: '管理端测试', avatar: 3 },
  });
  assert.equal(updated.statusCode, 200);
  assert.equal((await app.inject({ url: '/profile', headers: guestHeaders })).json().nickname, '管理端测试');
  const rotated = await app.inject({
    url: '/admin/password',
    method: 'POST',
    headers: { cookie },
    payload: { current: password, password: 'updated password' },
  });
  assert.equal(rotated.statusCode, 200);
  for (const expired of [cookie, second])
    assert.equal((await app.inject({ url, headers: { cookie: expired } })).statusCode, 401);
  const current = String(rotated.headers['set-cookie']).split(';')[0];
  assert.equal((await app.inject({ url, headers: { cookie: current } })).statusCode, 200);
  await app.inject({ url: '/admin/logout', method: 'POST', headers: { cookie: current } });
  assert.equal((await app.inject({ url, headers: { cookie: current } })).statusCode, 401);
});
