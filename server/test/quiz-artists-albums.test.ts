import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import { DiscoveryCatalog } from '../src/discovery.js';

const sql = (name: string) => readFileSync(new URL('../sql/' + name + '.sql', import.meta.url), 'utf8');

test('quiz migration appends new musicians after operator ordering and preserves curated edits', async t => {
  const db = new DatabaseSync(':memory:');
  t.after(() => db.close());
  db.exec(sql('discovery'));
  db.prepare('UPDATE discovery_featured_artists SET position=75 WHERE artist_id=?').run('300117743');
  db.prepare('UPDATE discovery_artists SET name=? WHERE id=?').run('运营名称', '300117743');
  db.prepare('DELETE FROM discovery_featured_artists WHERE artist_id=?').run('41760704');
  const seed = sql('quiz-artists-albums');
  db.exec(seed);
  const before = db.prepare('SELECT * FROM discovery_featured_artists ORDER BY position').all();
  assert.equal(before.find(a => a.artist_id === '300117743')?.position, 75);
  assert.equal(before.some(a => a.artist_id === '41760704'), false);
  assert.ok(before.filter(a => Number(a.position) > 75).length >= 35);
  db.exec(seed);
  assert.deepEqual(db.prepare('SELECT * FROM discovery_featured_artists ORDER BY position').all(), before);
  db.prepare('UPDATE discovery_regions SET checked_at=?').run(Date.now());
  const catalog = new DiscoveryCatalog(db);
  const cn = await catalog.discoverArtists('CN');
  const us = await catalog.discoverArtists('US');
  assert.deepEqual(cn.featured, us.featured);
  assert.equal(cn.featured.find(a => a.id === '300117743')?.title, '运营名称');
  assert.ok(cn.featured.every(a => a.playableCount! >= 10 && a.artwork?.startsWith('https:')));
  assert.ok(us.popular.every(a => a.storefront === 'US'));
});

test('default albums have validated edition IDs and remain in editorial order across a chart refresh', async t => {
  const db = new DatabaseSync(':memory:');
  t.after(() => db.close());
  db.exec(sql('discovery'));
  db.exec(sql('quiz-artists-albums'));
  const catalog = new DiscoveryCatalog(db);
  const original = await catalog.discoverAlbums();
  assert.ok(original.entries.length >= 45);
  assert.equal(new Set(original.entries.map(e => e.id)).size, original.entries.length);
  assert.ok(original.entries.some(e => e.title === '启示录'));
  assert.ok(original.entries.some(e => e.title === 'Future Nostalgia'));
  assert.ok(original.entries.every(e => e.kind === 'album' && e.playableCount! >= 4 && e.trackCount! >= 4 && e.artwork));
  const shared = original.entries.find(e => e.storefront === 'TW')!;
  db.prepare('UPDATE discovery_classic_albums SET position=-1 WHERE storefront=? AND album_id=?').run(shared.storefront, shared.id);
  db.prepare('UPDATE discovery_albums SET title=? WHERE storefront=? AND id=?').run('编辑指定专辑标题', shared.storefront, shared.id);
  db.exec("UPDATE discovery_album_feeds SET checked_at=0 WHERE region='CN'");
  t.mock.method(globalThis, 'fetch', async (input: URL | string) => {
    if (new URL(input).hostname === 'rss.marketingtools.apple.com') {
      return Response.json({ feed: {
        updated: '2027-02-01T00:00:00Z',
        results: [{ id: shared.id, name: '本周榜单命名', artistName: '歌手', kind: 'albums', artworkUrl100: 'https://example.org/new.jpg' }],
      } });
    }
    return Response.json({ results: [{ collectionId: Number(shared.id), collectionType: 'Album', trackCount: 11 }] });
  });
  const chart = await catalog.discoverAlbums('chart');
  assert.equal(chart.entries.length, 1);
  const featured = await catalog.discoverAlbums();
  assert.equal(featured.entries.length, original.entries.length);
  assert.equal(featured.entries[0].title, '编辑指定专辑标题');
  assert.equal(featured.entries[0].id, shared.id);
  assert.equal(featured.sourceLabel, 'RiffRush 精选 · 经典专辑');
});
