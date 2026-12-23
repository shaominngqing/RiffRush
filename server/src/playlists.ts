import type { DatabaseSync } from 'node:sqlite';
import { studioTracks } from './studio-playlists.js';
import { z } from 'zod';
import { CatalogError, uniqueTracks, type CatalogEntry, type Selection, type Track } from './catalog.js';

const songPage = z.object({
  next: z.string().optional(),
  data: z.array(z.object({ type: z.string(), id: z.string(), attributes: z.object({
    name: z.string(), artistName: z.string(), artwork: z.object({ url: z.string() }).optional(),
  }).optional() })),
});

export function importLegacyLicensedAudio(db: DatabaseSync, raw: string) {
  const legacy = z.record(z.string(), z.url({ protocol: /^https$/ })).parse(JSON.parse(raw));
  const add = db.prepare(`INSERT INTO licensed_track_audio (source, track_id, audio_url)
    VALUES (?, ?, ?) ON CONFLICT(source, track_id) DO NOTHING`);
  for (const [id, url] of Object.entries(legacy)) {
    if (id.startsWith('netease:')) add.run('netease', id.slice('netease:'.length), url);
    else add.run('itunes', id, url);
  }
}

export function licensedPlaylistAudio(db: DatabaseSync): Record<string, string> {
  const rows = db.prepare('SELECT source, track_id, audio_url FROM licensed_track_audio').all();
  return Object.fromEntries(rows.map(row => [
    row.source === 'netease' ? 'netease:' + row.track_id : String(row.track_id), String(row.audio_url),
  ]));
}

export async function playlistDetail(db: DatabaseSync, selection: Selection) {
  const row = db.prepare(`SELECT playlist_key, title, subtitle, artwork FROM classic_playlists
    WHERE source=? AND storefront=? AND external_id=?`).get(selection.source, selection.storefront, selection.id);
  if (!row) throw new CatalogError('找不到这张歌单');
  const entry: CatalogEntry = { ...selection, title: String(row.title), subtitle: String(row.subtitle),
    ...(row.artwork ? { artwork: String(row.artwork) } : {}) };
  if (entry.source === 'studio') {
    const tracks = studioTracks(db, Number(row.playlist_key));
    return { entry: { ...entry, trackCount: tracks.length }, tracks };
  }
  const tracks: Track[] = [];
  const listing: {title: string; artist: string}[] = [];
  const token = process.env.APPLE_MUSIC_DEVELOPER_TOKEN;
  if (!token) return { entry, tracks, listing, notice: '这张 Apple Music 歌单暂时只能收藏。可在发现页选择其他歌单开局。' };
  const licensed = licensedPlaylistAudio(db);
  let path: string | undefined = '/v1/catalog/' + entry.storefront.toLowerCase() + '/playlists/' + entry.id + '/tracks?limit=100';
  while (path) {
    const page: Response = await fetch('https://api.music.apple.com' + path, {
      headers: { Authorization: 'Bearer ' + token }, signal: AbortSignal.timeout(10000),
    });
    if (!page.ok) throw new CatalogError('Apple Music 歌单暂时无法读取，请稍后重试');
    const body = songPage.parse(await page.json());
    for (const item of body.data) {
      if (item.type !== 'songs' || !item.attributes) continue;
      const {name: title, artistName: artist, artwork} = item.attributes;
      listing.push({title, artist});
      if (licensed[item.id]) tracks.push({ source: 'applemusic', id: item.id, title, artist,
        artwork: artwork?.url.replace('{w}', '320').replace('{h}', '320') ?? '', previewUrl: licensed[item.id] });
    }
    path = body.next;
  }
  return { entry, listing, tracks: uniqueTracks(tracks) };
}
