import assert from 'node:assert/strict';
import test from 'node:test';
import { buildApp } from '../src/app.js';
import { SqliteStore } from '../src/sqlite-store.js';
import type { CatalogDetail, MusicCatalog } from '../src/catalog.js';

test('edited catalog content reaches public clients, invalid publications roll back and deletions clean placements', async (t) => {
  const store = new SqliteStore(':memory:');
  let token = '';
  const tracks = Array.from({ length: 10 }, (_, i) => ({
    source: 'itunes',
    id: String(999100 + i),
    title: '测试歌曲' + i,
    artist: '测试艺人',
    artwork: '',
    previewUrl: 'https://example.org/song.m4a',
  }));
  const catalog: MusicCatalog = {
    search: async () => [],
    tracks: async (s) =>
      ({ entry: { ...s, title: '目录专场', subtitle: '艺人', trackCount: 14 }, tracks }) as CatalogDetail,
  };
  const { app } = await buildApp(
    {
      mode: 'self-hosted',
      onAdminSetup: (v) => {
        token = v;
      },
    },
    store,
    catalog,
  );
  t.after(async () => {
    await app.close();
    store.db.close();
  });
  const login = await app.inject({
    url: '/admin/setup',
    method: 'POST',
    payload: { token, password: 'integration password' },
  });
  const cookie = String(login.headers['set-cookie']).split(';')[0];
  async function request(
    path: string,
    method: 'GET' | 'POST' | 'PUT' | 'DELETE' = 'GET',
    payload?: object,
    status = 200,
  ) {
    const response = await app.inject({ url: '/admin/data/' + path, method, payload, headers: { cookie } });
    assert.equal(response.statusCode, status, path + ' ' + response.body.slice(0, 150));
    return response.json();
  }
  const localAlbums = await request('pick-search?kind=album&q=&storefront=US&online=0');
  assert.ok(localAlbums.rows.length);
  assert.ok(localAlbums.rows.every((item: { storefront: string }) => item.storefront === 'US'));
  const localArtists = await request('pick-search?kind=artist&q=300117743&storefront=US&online=0');
  assert.equal(localArtists.rows[0].storefront, 'US');
  const publicGet = async (path: string) => (await app.inject(path)).json();
  const initial = await publicGet('/catalog/client-config');
  assert.equal(initial.placements.home.length, 4);
  const imported = await request('recordings/import', 'POST', {
    source: 'itunes',
    kind: 'album',
    id: '42',
    storefront: 'HK',
  });
  for (const track of tracks)
    store.db
      .prepare('INSERT INTO licensed_track_audio(source,track_id,audio_url) VALUES(?,?,?)')
      .run('itunes', track.id, track.previewUrl);
  const refs = imported.tracks.map(({ storefront, id }: { storefront: string; id: string }) => ({ storefront, id }));
  const category = await request('categories', 'POST', { title: '测试分类', position: 1 });
  const data = {
    title: '测试歌单',
    description: '编辑器',
    position: 1,
    listed: true,
    artwork: '',
    storefront: 'HK',
    categories: [category.id],
    tracks: refs,
  };
  const { id } = await request('themes', 'POST', data);
  const list = (await publicGet('/catalog/playlists?category=' + encodeURIComponent('测试分类'))).entries;
  assert.equal(list[0].id, id);
  assert.equal(list[0].playableCount, 10);
  await request('themes/' + id, 'PUT', { ...data, title: '不应提交', tracks: refs.slice(0, 2) }, 400);
  assert.equal((await request('themes/' + id)).title, data.title);
  await request('themes/' + id, 'PUT', { ...data, tracks: refs.slice().reverse() });
  assert.deepEqual((await request('themes/' + id)).tracks, refs.slice().reverse());
  const settings = { ...initial.settings, homeTitle: '今晚听什么', clipSeconds: 5 };
  await request('client-config', 'PUT', { settings, placements: { home: [id], search: [] } });
  assert.deepEqual((await publicGet('/catalog/client-config')).placements, { home: [id], search: [] });
  await request('themes/' + id, 'PUT', { ...data, listed: false });
  assert.deepEqual((await publicGet('/catalog/client-config')).placements.home, []);
  assert.deepEqual((await request('client-config')).placements.home, [id]);
  await request(
    'client-config',
    'PUT',
    { settings: { ...settings, homeTitle: '回滚' }, placements: { home: ['missing'], search: [] } },
    400,
  );
  assert.equal((await request('client-config')).settings.homeTitle, '今晚听什么');
  await request('categories/' + category.id, 'DELETE');
  assert.deepEqual((await request('themes/' + id)).categories, []);
  await request('themes/' + id, 'DELETE');
  assert.deepEqual((await request('client-config')).placements.home, []);
  await request('themes/' + id, 'GET', undefined, 404);
  store.db.prepare('UPDATE discovery_regions SET checked_at=?').run(Date.now());
  for (const kind of ['artist', 'album']) {
    const item = { id: '999001', storefront: 'HK' };
    await request('picks/' + kind, 'POST', item);
    await request('picks/' + kind, 'POST', item, 409);
    await request('picks/' + kind, 'PUT', { ...item, title: '运营精选', subtitle: '艺人', artwork: '', rank: 1 });
    const url = kind === 'artist' ? '/catalog/artists/discover' : '/catalog/albums/discover';
    const prop = kind === 'artist' ? 'featured' : 'entries';
    assert.equal((await publicGet(url))[prop][0].title, '运营精选');
    await request('picks/' + kind + '?storefront=HK&id=' + item.id, 'DELETE');
    assert.ok(!(await publicGet(url))[prop].some((e: { id: string }) => e.id === item.id));
    await request('picks/' + kind, 'POST', item);
    assert.equal((await request('picks/' + kind)).rows.at(-1).playableCount, 10);
  }
  await request('regions', 'PUT', { code: 'JP', name: '日本', position: 7 });
  assert.ok((await publicGet('/catalog/artists/discover')).regions.some((r: { code: string }) => r.code === 'JP'));
  await request('suggestions/all', 'PUT', { terms: ['星夜', '合唱'] });
  assert.deepEqual(
    (await publicGet('/catalog/search/suggestions')).entries
      .filter((r: { kind: string }) => r.kind === 'all')
      .map((r: { term: string }) => r.term),
    ['星夜', '合唱'],
  );
  await request('nickname-terms/theme', 'PUT', { terms: ['薄荷'] });
  await request('nickname-terms/music', 'PUT', { terms: ['鼓手'] });
  const uid = store.issueGuest().sub;
  assert.equal((await store.profile(uid)).nickname, '薄荷鼓手');
  for (const path of ['themes', 'picks/artist', 'nickname-terms', 'client-config']) {
    assert.equal((await app.inject({ url: '/admin/data/' + path })).statusCode, 401);
  }
  assert.deepEqual(store.db.prepare('PRAGMA foreign_key_check').all(), []);
});
