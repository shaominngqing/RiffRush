import type { DatabaseSync } from 'node:sqlite';
import { z } from 'zod';
import { CatalogError, uniqueTracks, type CatalogEntry, type Track } from './catalog.js';
import { licensedPlaylistAudio } from './playlists.js';
import { matchBundledRecording } from './studio-playlists.js';

const musicHosts = new Set(['music.163.com', 'y.music.163.com', 'm.music.163.com']);
const shortHosts = new Set(['163cn.tv', 'www.163cn.tv']);
const invalidShare = '请粘贴网易云音乐的公开歌单分享链接';
export async function resolveNeteasePlaylistId(text: string): Promise<string> {
  const shared = text.replace(/\\:/g, ':').match(/https?:\/\/[^\s<>"，。；）】]+/i)?.[0];
  let url = shared ? URL.parse(shared) : null;
  for (let redirects = 0; url && redirects < 4; redirects++) {
    if (url.username || url.password || url.port) break;
    if (musicHosts.has(url.hostname)) {
      const path = url.hash.startsWith('#/') ? new URL(url.hash.slice(1), url.origin) : url;
      const queryId = /^\/(?:g\/)?(?:m\/)?playlist\/?$/.test(path.pathname) && path.searchParams.get('id');
      const id = queryId || path.pathname.match(/^\/(?:g\/)?(?:m\/)?playlist\/(\d+)(?:\/|$)/)?.[1];
      if (id && /^\d{1,16}$/.test(id)) return id;
      break;
    }
    if (!shortHosts.has(url.hostname)) break;
    url.protocol = 'https:';
    const response = await fetch(url, { redirect: 'manual', signal: AbortSignal.timeout(8000) })
      .catch(() => { throw new CatalogError('网易云分享短链接暂时无法打开，请稍后重试'); });
    const location = response.headers.get('location');
    await response.body?.cancel();
    if (!location || response.status < 300 || response.status >= 400) break;
    url = URL.parse(location, url);
  }
  throw new CatalogError(invalidShare);
}

const playlist = z.object({
  id: z.number(), name: z.string(), trackCount: z.number(), tags: z.array(z.string()),
  coverImgUrl: z.string(), creator: z.object({ nickname: z.string() }),
});
const detailPage = z.object({ code: z.literal(200), playlist: playlist.extend({
  privacy: z.literal(0), trackIds: z.array(z.object({ id: z.number() })),
}) });
const songPage = z.object({ code: z.literal(200), songs: z.array(z.object({
  id: z.number(), name: z.string(), artists: z.array(z.object({ name: z.string() })),
  album: z.object({ picUrl: z.string().nullish() }),
})) });
async function readPage<T>(path: string, params: Record<string, string>, schema: z.ZodType<T>, error: string) {
  const url = new URL(path, 'https://music.163.com');
  url.search = new URLSearchParams(params).toString();
  try {
    const response = await fetch(url, { signal: AbortSignal.timeout(10000) });
    if (response.ok) return schema.parse(await response.json());
  } catch {
    // Expose one actionable provider error to the caller for timeouts and invalid responses.
  }
  throw new CatalogError(error);
}

function catalogEntry(p: z.infer<typeof playlist>, playableCount?: number): CatalogEntry {
  return { source: 'netease', kind: 'playlist', storefront: 'CN', id: String(p.id),
    title: p.name, subtitle: p.creator.nickname, artwork: p.coverImgUrl.replace(/^http:/, 'https:'),
    tags: p.tags, trackCount: p.trackCount, playableCount };
}

export async function neteasePlaylistDetail(db: DatabaseSync, id: string, licensed = licensedPlaylistAudio(db)) {
  const { playlist: data } = await readPage('/api/v6/playlist/detail', { id }, detailPage,
    '无法读取这张网易云公开歌单，请检查链接或稍后重试');
  const ids = data.trackIds.map(track => track.id);
  const listing: { id: string; title: string; artist: string; catalogTrackId?: string }[] = [];
  const playable: Track[] = [];
  // The public song endpoint returns at most 201 entries even for a larger request.
  const batches: number[][] = [];
  for (let i = 0; i < ids.length; i += 200) batches.push(ids.slice(i, i + 200));
  for (let i = 0; i < batches.length; i += 4) {
    const group = batches.slice(i, i + 4);
    const pages = await Promise.all(group.map(batch =>
      readPage('/api/song/detail', { ids: JSON.stringify(batch) }, songPage, '网易云歌单的曲目暂时无法读取，请稍后重试')));
    const byId = new Map(pages.flatMap(page => page.songs).map(song => [song.id, song]));
    for (const trackId of group.flat()) {
      const song = byId.get(trackId);
      if (!song) continue;
      const artist = song.artists.map(a => a.name).join(' / ');
      listing.push({ id: String(trackId), title: song.name, artist });
      const previewUrl = licensed['netease:' + trackId] ?? matchBundledRecording(db, song.name, artist);
      if (previewUrl) playable.push({ source: 'netease', id: String(trackId), title: song.name, artist,
        artwork: song.album.picUrl?.replace(/^http:/, 'https:') ?? '', previewUrl });
    }
  }
  const tracks = uniqueTracks(playable);
  const entry = catalogEntry(data, tracks.length);
  const notice = listing.length < data.trackCount ? '部分曲目暂时无法从网易云读取。' : undefined;
  return { entry, listing, tracks, notice };
}
