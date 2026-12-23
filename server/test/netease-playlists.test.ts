import test from 'node:test';
import { SqliteStore } from '../src/sqlite-store.js';
import assert from 'node:assert/strict';
import { neteasePlaylistDetail, resolveNeteasePlaylistId } from '../src/netease-playlists.js';

test('extracts shared playlist links, follows NetEase short links and rejects other content', async t => {
  assert.equal(await resolveNeteasePlaylistId(String.raw`分享歌单: 李荣浩 https\://music.163.com/m/playlist?id=2860516012&creatorId=538828994`), '2860516012');
  assert.equal(await resolveNeteasePlaylistId('https://music.163.com/#/playlist?id=123'), '123');
  t.mock.method(globalThis, 'fetch', async (url: URL) => {
    assert.equal(url.hostname, '163cn.tv');
    return Response.redirect(url.pathname === '/valid' ? 'https://y.music.163.com/g/m/playlist?id=123' : 'https://other.example/playlist?id=123');
  });
  assert.equal(await resolveNeteasePlaylistId('https://163cn.tv/valid'), '123');
  for (const url of ['https://music.163.com/song?id=123', 'https://music.163.com.evil.example/playlist?id=123', 'https://163cn.tv/invalid']) {
    await assert.rejects(resolveNeteasePlaylistId(url), /公开歌单/);
  }
});

test('resolves all track IDs in playlist order and only returns matched playable recordings', async t => {
  const { db } = new SqliteStore(':memory:');
  t.after(() => db.close());
  db.exec(`INSERT INTO licensed_track_audio (source, track_id, audio_url) VALUES
    ('netease', '202', 'https://example.org/licensed.m4a'),
    ('itunes', '3', 'https://example.org/apple-only.m4a')`);
  const ids = Array.from({ length: 202 }, (_, i) => i + 1);
  const batches: number[] = [];
  t.mock.method(globalThis, 'fetch', async (url: URL) => {
    if (url.pathname === '/api/v6/playlist/detail') return Response.json({ code: 200, playlist: {
      id: 123, name: '测试歌单', trackCount: 202, tags: ['华语'], coverImgUrl: '', creator: { nickname: '听众' },
      privacy: 0, trackIds: ids.map(id => ({ id })), tracks: ids.slice(0, 10),
    } });
    assert.equal(url.pathname, '/api/song/detail');
    const batch: number[] = JSON.parse(url.searchParams.get('ids')!);
    batches.push(batch.length);
    return Response.json({ code: 200, songs: batch.reverse().map(id => ({
      id, name: id <= 2 ? 'Sneaky Snitch' : '歌曲 ' + id, artists: [{ name: id === 1 ? 'Kevin MacLeod' : '翻唱者' }],
      album: {}, mp3Url: 'https://example.org/unlicensed.mp3',
    })) });
  });
  const result = await neteasePlaylistDetail(db, '123');
  assert.deepEqual(batches, [200, 2]);
  assert.equal(result.entry.playableCount, 2);
  assert.deepEqual(result.tracks.map(t => t.id), ['1', '202']);
  assert.equal(result.tracks[0].previewUrl, 'asset:assets/melodies/USUAN1100772.m4a');
  assert.equal(result.listing.length, 202);
  assert.equal(result.listing.at(-1)?.title, '歌曲 202');
});
