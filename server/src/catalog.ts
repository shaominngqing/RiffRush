import type { DatabaseSync } from 'node:sqlite';
import { playlistDetail, licensedPlaylistAudio } from './playlists.js';
import { neteasePlaylistDetail } from './netease-playlists.js';
import { DiscoveryCatalog } from './discovery.js';
import { z } from 'zod';
import { Converter } from 'opencc-js/t2cn';
export const simplified = Converter({ from: 't', to: 'cn' });

export class CatalogError extends Error {}

export const storefrontCode = z.string().regex(/^[A-Z]{2}$/);

export const itunesSelection = z.object({
  source: z.literal('itunes'), id: z.string().regex(/^\d+$/),
  kind: z.enum(['artist', 'album', 'song']), storefront: storefrontCode.default('HK'),
});
export const selectionSchema = z.union([itunesSelection, z.object({
  source: z.enum(['studio', 'applemusic']), kind: z.literal('playlist'),
  storefront: z.literal('CN'), id: z.string().regex(/^([a-z][a-z-]{0,39}|pl\.[A-Za-z0-9]+)$/),
}), z.object({
  source: z.literal('netease'), kind: z.literal('playlist'), storefront: z.literal('CN'),
  id: z.string().regex(/^\d{1,16}$/),
}), z.object({
  source: z.literal('theme'), kind: z.literal('playlist'), storefront: storefrontCode,
  id: z.string().regex(/^[a-z][a-z0-9-]{0,63}$/),
})]);
export type Selection = z.infer<typeof selectionSchema>;
export type CatalogEntry = Selection & {
  title: string; subtitle: string; trackCount?: number; artwork?: string;
  artists?: string[]; artistPortraits?: {name: string; artwork: string}[]; sourceLabel?: string;
  tags?: string[]; recognizedCount?: number; playableCount?: number; personalPlayback?: boolean; published?: boolean;
};
export type Track = { source: string; id: string; title: string; artist: string; artwork: string; previewUrl: string };
export type CatalogDetail = {
  entry: CatalogEntry; tracks: Track[]; artist?: CatalogEntry;
  listing?: { id?: string; title: string; artist: string; catalogTrackId?: string }[]; notice?: string;
};
export interface MusicCatalog {
  search(term: string, kind: Selection['kind'], storefront: string, includeArtwork?: boolean): Promise<CatalogEntry[]>;
  tracks(selection: Selection, uid?: string): Promise<CatalogDetail>;
}
const appleItem = z.object({
  wrapperType: z.string().optional(), kind: z.string().optional(), artistId: z.number().optional(),
  artistName: z.string().optional(), artistType: z.string().optional(), artistLinkUrl: z.string().optional(),
  trackId: z.number().optional(), trackName: z.string().optional(), collectionId: z.number().optional(),
  collectionName: z.string().optional(), trackCount: z.number().optional(), artworkUrl100: z.string().optional(), previewUrl: z.string().url().optional(),
});
type AppleItem = z.infer<typeof appleItem>;
const responseSchema = z.object({ results: z.array(appleItem) });

// Only metadata is cached. Audio always comes directly from the provider.
export class ITunesCatalog implements MusicCatalog {
  constructor(private readonly db: DatabaseSync, private readonly discovery = new DiscoveryCatalog(db)) {}
  private cache = new Map<string, { expires: number; data: AppleItem[] }>();
  private pending = new Map<string, Promise<AppleItem[]>>();
  private async query(path: string, params: Record<string, string>, timeoutMs = 20000) {
    const url = new URL(path, 'https://itunes.apple.com');
    url.search = new URLSearchParams(params).toString();
    const key = url.href;
    const hit = this.cache.get(key);
    if (hit && hit.expires > Date.now()) return hit.data;
    if (this.pending.has(key)) return this.pending.get(key)!;
    const request = (async () => {
      const res = await fetch(url, { signal: AbortSignal.timeout(timeoutMs) });
      if (!res.ok) throw new CatalogError('音乐目录暂时无法连接，请稍后重试');
      const data = responseSchema.parse(await res.json()).results.map(item => ({
        ...item,
        artistName: item.artistName && simplified(item.artistName),
        trackName: item.trackName && simplified(item.trackName),
        collectionName: item.collectionName && simplified(item.collectionName),
        artworkUrl100: item.artworkUrl100?.replace('100x100', '600x600'),
      }));
      if (this.cache.size > 400) this.cache.delete(this.cache.keys().next().value!);
      this.cache.set(key, { expires: Date.now() + 3600000, data });
      return data;
    })();
    this.pending.set(key, request);
    try { return await request; } finally { this.pending.delete(key); }
  }
  async search(term: string, kind: Selection['kind'], storefront: string, includeArtwork = true) {
    if (kind === 'playlist') return this.discovery.themeDirectory(term);
    const name = simplified(term.trim()).toLowerCase();
    const featured = kind === 'artist'
      ? this.discovery.featuredArtists(storefront).filter(artist => artist.title.toLowerCase() === name) : [];
    const items = await this.query('/search', { term, country: storefront, media: 'music',
      entity: kind === 'artist' ? 'musicArtist' : kind, limit: '40' }).catch(error => {
        if (featured.length) return [];
        throw error;
      });
    // Clients can display results first, then request covers using cached metadata.
    const covers = includeArtwork && kind === 'artist' && items.length
      ? await this.query('/lookup', { id: items.map(x => x.artistId).filter(Boolean).join(','), country: storefront, entity: 'album', limit: '1' }).catch(() => [] as AppleItem[])
      : [];
    const results = items.flatMap((x): CatalogEntry[] => {
      const id = kind === 'artist' ? x.artistId : kind === 'album' ? x.collectionId : x.trackId;
      const title = kind === 'artist' ? x.artistName : kind === 'album' ? x.collectionName : x.trackName;
      if (!id || !title) return [];
      return [{ source: 'itunes', id: String(id), kind, storefront: storefront as Selection['storefront'],
        title, subtitle: kind === 'artist' ? '歌手专场' : (x.artistName ?? ''), artwork: x.artworkUrl100 ?? covers.find(c => c.artistId === x.artistId && c.artworkUrl100)?.artworkUrl100 }];
    });
    return [...featured, ...results.filter(result => !featured.some(artist => artist.id === result.id))];
  }
  private async matchedNeteasePlaylist(id: string) {
    const licensed = licensedPlaylistAudio(this.db);
    const detail = await neteasePlaylistDetail(this.db, id, licensed);
    const key = (value: string) => simplified(value.normalize('NFKC')).trim().toLowerCase().replace(/\s+/g, ' ');
    const identity = (artist: string, title: string) => JSON.stringify([
      key(artist).replace(/ (?:&|\/) /g, ' / '),
      key(title).replace(/\s*\((?:电影|电视剧)《[^》]+》(?:片尾曲|片头曲|主题曲|插曲)\)$/, ''),
    ]);
    const personalPlayback = process.env.PLAYLIST_PERSONAL_PLAYBACK === '1';
    const candidates = new Map<string, { id: string; audio?: string; artwork?: string }>();
    const frequencies = new Map<string, number>();
    for (const song of detail.listing) {
      frequencies.set(song.artist, (frequencies.get(song.artist) ?? 0) + 1);
    }

    // Keep large imports inside the app's request timeout. Warm searches reuse
    // the same metadata cache as the home screen.
    const deadline = Date.now() + 9000;
    let partial = false;
    const search = async (terms: string[]) => {
      for (let i = 0; i < terms.length; i += 3) {
        const remaining = deadline - Date.now();
        if (remaining <= 0 || partial) { partial = true; return; }
        await Promise.all(terms.slice(i, i + 3).map(async term => {
          const country = /[\u4e00-\u9fff]/.test(term) ? 'HK' : 'US';
          try {
            const items = await this.query('/search', { term, country, media: 'music', entity: 'song', limit: '200' }, remaining);
            for (const item of items) {
              if (!item.trackId || !item.artistName || !item.trackName || item.kind !== 'song') continue;
              const pair = identity(item.artistName, item.trackName);
              const trackId = String(item.trackId);
              const audio = licensed[trackId] ?? (personalPlayback ? item.previewUrl : undefined);
              const prior = candidates.get(pair);
              if (!prior || (!prior.audio && audio) || licensed[trackId]) {
                candidates.set(pair, { id: trackId, audio, artwork: item.artworkUrl100 });
              }
            }
          } catch {
            partial = true;
          }
        }));
      }
    };
    const frequent = [...frequencies].filter(([, n]) => n > 1).sort((a, b) => b[1] - a[1]);
    await search(frequent.map(([artist]) => artist));
    // An artist's first 200 results may omit an album track. Search missing
    // titles directly, preserving version qualifiers such as Live and Remix.
    const missing = detail.listing.filter(s => {
      const match = candidates.get(identity(s.artist, s.title));
      return !match || (personalPlayback && !match.audio);
    });
    await search([...new Set(missing.map(s => s.title + ' ' + s.artist))]);

    const playableById = new Map(detail.tracks.map(t => [t.id, t]));
    for (const song of detail.listing) {
      const match = candidates.get(identity(song.artist, song.title));
      song.catalogTrackId = match?.id;
      if (match?.audio && !playableById.has(song.id)) {
        playableById.set(song.id, { source: 'netease', id: song.id, title: song.title, artist: song.artist,
          artwork: match.artwork ?? detail.entry.artwork ?? '', previewUrl: match.audio });
      }
    }
    detail.tracks = uniqueTracks(detail.listing.flatMap(s => playableById.get(s.id) ?? []));
    detail.entry.personalPlayback = personalPlayback;
    detail.entry.playableCount = detail.tracks.length;
    detail.entry.recognizedCount = detail.listing.filter(s => s.catalogTrackId).length;
    if (partial) detail.notice = [detail.notice, '部分曲目尚未完成曲库识别，可重新打开歌单查看。'].filter(Boolean).join(' ');
    return detail;
  }
  async tracks(selection: Selection): Promise<CatalogDetail> {
    if (selection.source === 'theme') return this.discovery.themeTracks(selection);
    if (selection.source === 'netease') return this.matchedNeteasePlaylist(selection.id);
    if (selection.kind === 'playlist') return playlistDetail(this.db, selection);
    const items = await this.query('/lookup', { id: selection.id, country: selection.storefront, entity: 'song', limit: '200' });
    const head = items[0];
    if (!head) throw new CatalogError('这个地区暂时找不到该曲目');
    // Selecting a song opens its artist's challenge, rather than repeating one song.
    if (selection.kind === 'song') {
      if (!head.artistId) throw new CatalogError('暂时无法找到这首歌的歌手');
      return this.tracks({ ...selection, id: String(head.artistId), kind: 'artist' });
    }
    const entry: CatalogEntry = { ...selection,
      title: selection.kind === 'album' ? head.collectionName! : head.artistName!,
      ...(selection.kind === 'album' && head.trackCount != null ? {trackCount: head.trackCount} : {}),
      subtitle: selection.kind === 'album' ? (head.artistName ?? '') : '歌手专场',
      artwork: selection.kind === 'artist' ? this.discovery.knownArtistPortrait(selection.id) ?? head.artworkUrl100 : head.artworkUrl100 ?? items.find(x => x.artworkUrl100)?.artworkUrl100 };
    const tracks = items.flatMap((x): Track[] => x.kind === 'song' && x.trackId && x.trackName && x.previewUrl
      ? [{ source: 'itunes', id: String(x.trackId), title: x.trackName, artist: x.artistName ?? entry.title,
        artwork: x.artworkUrl100 ?? '', previewUrl: x.previewUrl }] : []);
    return { entry, tracks: uniqueTracks(tracks), artist: head.artistId ? {
      source: 'itunes', id: String(head.artistId), kind: 'artist', storefront: selection.storefront,
      title: head.artistName ?? entry.title, subtitle: '歌手专场', artwork: entry.artwork,
    } : undefined };
  }
}

export function uniqueTracks(tracks: Track[]) {
  const seen = new Set<string>();
  return tracks.filter(t => {
    // Collapse alternate release/version labels when choosing questions and options.
    const key = t.title.normalize('NFKC').replace(/\([^)]*\)|\[[^\]]*\]/g, '').replace(/\s+/g, '').toLowerCase();
    if (!key || seen.has(key)) return false;
    seen.add(key); return true;
  });
}
export function shuffle<T>(items: T[], random = Math.random): T[] {
  const result = [...items];
  for (let i = result.length - 1; i > 0; i--) { const j = Math.floor(random() * (i + 1)); [result[i], result[j]] = [result[j], result[i]]; }
  return result;
}
export type Question = { track: Track; options: string[]; optionArtwork?: string[]; optionArtists?: string[]; correct: number };
export function makeQuestions(tracks: Track[], allowShort = false, lastPlayed?: ReadonlyMap<string, number>): Question[] {
  const pool = uniqueTracks(tracks);
  if (pool.length < (allowShort ? 4 : 10)) throw new CatalogError(allowShort ? '这个专场可用歌曲不足 4 首' : '可用的不同歌曲不足 10 首，换个歌手试试');
  const candidates = shuffle(pool);
  if (lastPlayed?.size) candidates.sort((a, b) => (lastPlayed.get(a.id) ?? -1) - (lastPlayed.get(b.id) ?? -1));
  return candidates.slice(0, 10).map(track => makeQuestion(track, pool));
}
export function makeQuestion(track: Track, pool: Track[]): Question {
  const choices = shuffle([track, ...shuffle(pool.filter(t => t.id !== track.id)).slice(0, 3)]);
  return { track, options: choices.map(t => t.title), optionArtwork: choices.map(t => t.artwork), optionArtists: choices.map(t => t.artist), correct: choices.indexOf(track) };
}
