import { z } from 'zod';
import type { DatabaseSync } from 'node:sqlite';
import { CatalogError, simplified, uniqueTracks, type CatalogDetail, type CatalogEntry, type Selection, type Track } from './catalog.js';
import { licensedPlaylistAudio } from './playlists.js';
import { matchBundledRecording } from './studio-playlists.js';

const label = z.object({ label: z.string() });
const songFeed = z.object({ feed: z.object({ updated: label, entry: z.array(z.object({
  id: z.object({ attributes: z.object({ 'im:id': z.string() }) }), 'im:name': label,
  'im:artist': label.extend({ attributes: z.object({ href: z.string() }).optional() }),
  'im:image': z.array(label), link: z.union([z.object({ attributes: z.object({ href: z.string(), type: z.string().optional() }) }),
    z.array(z.object({ attributes: z.object({ href: z.string(), type: z.string().optional() }) }))]),
})) }) });
const chartDate = z.string().refine(value => Number.isFinite(Date.parse(value)));
const regionalFeed = z.object({ feed: z.object({ updated: chartDate, results: z.array(z.object({
  artistId: z.string().optional(), artistName: z.string(),
})) }) });
const albumFeed = z.object({ feed: z.object({ updated: chartDate, results: z.array(z.object({
  kind: z.string(), id: z.string(), name: z.string(), artistId: z.string().optional(), artistName: z.string(), artworkUrl100: z.string(),
})) }) });
const albumLookup = z.object({ results: z.array(z.object({
  collectionId: z.number(), collectionType: z.string(), trackCount: z.number(),
})) });

const hour = 3600000;

type Theme = { id: string; title: string; description: string; storefront: string; genre_id: number; selection_mode: 'chart' | 'curated';
  artwork: string; track_count: number; region_name: string; updated_at: string; checked_at: number };
type Song = { id: string; title: string; artist: string; artwork: string; preview: string | null };
type Album = { id: string; title: string; subtitle: string; artwork: string; trackCount: number; storefront: string };

async function readFeed<T>(url: string, schema: z.ZodType<T>): Promise<T> {
  try {
    const response = await fetch(url, { signal: AbortSignal.timeout(5000) });
    if (response.ok) return schema.parse(await response.json());
  } catch {
    // Network failures and malformed feeds both use the last successful catalog refresh.
  }
  throw new CatalogError('Apple 音乐榜单暂时无法读取，请稍后重试');
}

function artistEntries(rows: Record<string, unknown>[], region: string, subtitle: string): CatalogEntry[] {
  return rows.map(a => ({ source: 'itunes', kind: 'artist', id: String(a.id), title: simplified(String(a.name)),
    storefront: typeof a.storefront === 'string' ? a.storefront : region,
    playableCount: typeof a.playableCount === 'number' ? a.playableCount : undefined,
    subtitle, artwork: a.artwork ? String(a.artwork) : undefined }));
}

export class DiscoveryCatalog {
  constructor(readonly db: DatabaseSync) {}

  private transaction(write: () => void) {
    this.db.exec('BEGIN IMMEDIATE');
    try { write(); this.db.exec('COMMIT'); }
    catch (error) { this.db.exec('ROLLBACK'); throw error; }
  }

  knownArtistPortrait(id: string) {
    const row = this.db.prepare('SELECT artwork FROM discovery_artists WHERE id=?').get(id);
    return typeof row?.artwork === 'string' ? row.artwork : undefined;
  }
  saveArtistPortrait(id: string, artwork: string) {
    this.db.prepare('INSERT INTO discovery_artists(id,artwork) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET artwork=excluded.artwork')
      .run(id, artwork);
  }

  private themeEntry(theme: Theme, personal: boolean, playableCount?: number): CatalogEntry {
    const artists = this.db.prepare(`SELECT a.name,a.artwork FROM discovery_theme_artists t
      JOIN discovery_artists a ON a.id=t.artist_id WHERE t.theme_id=? ORDER BY t.position`).all(theme.id) as
      { name: string; artwork: string | null }[];
    const credits = this.db.prepare('SELECT credit FROM discovery_theme_credits WHERE theme_id=? ORDER BY position')
      .all(theme.id) as { credit: string }[];
    const tags = this.db.prepare(`SELECT a.title FROM discovery_theme_audiences ta JOIN discovery_audiences a
      ON a.id=ta.audience_id WHERE ta.theme_id=? ORDER BY a.position`).all(theme.id).map(r => String(r.title));
    const count = playableCount ?? this.db.prepare('SELECT playable_count FROM discovery_theme_counts WHERE theme_id=? AND playback=?')
      .get(theme.id, personal ? 'personal' : 'licensed')?.playable_count as number | undefined;
    return { source: 'theme', kind: 'playlist', storefront: theme.storefront, id: theme.id,
      title: theme.title, subtitle: theme.description, artwork: theme.artwork,
      sourceLabel: theme.selection_mode === 'curated' ? 'RiffRush 精选题单' : 'iTunes Store · ' + theme.region_name + '分类歌曲榜',
      trackCount: theme.track_count, playableCount: count, tags,
      artists: [...new Set([...artists.map(a => a.name), ...credits.map(c => c.credit)].map(s => simplified(s)))],
      artistPortraits: artists.flatMap(a => a.artwork ? [{ name: simplified(a.name), artwork: a.artwork }] : []) };
  }

  private readonly themeQuery = `SELECT t.*, r.name AS region_name FROM discovery_themes t
    JOIN discovery_regions r ON r.code=t.storefront`;
  private nextDirectoryRefresh = 0;

  curatedRecordings(id: string, personal: boolean) {
    const rows = this.db.prepare(`SELECT s.id,s.title,s.credit AS artist,s.artwork,
        coalesce(l.audio_url,r.audio_uri,CASE WHEN ? THEN s.preview_url END) AS previewUrl
      FROM discovery_theme_tracks t JOIN discovery_tracks s ON (s.storefront,s.id)=(t.storefront,t.track_id)
      LEFT JOIN licensed_track_audio l ON l.source='itunes' AND l.track_id=s.id
      LEFT JOIN studio_recording_matches m ON m.artist=trim(s.credit) AND m.title=trim(s.title)
      LEFT JOIN studio_recordings r ON r.id=m.recording_id
      WHERE t.theme_id=? ORDER BY t.position`).all(Number(personal), id) as
      { id: string; title: string; artist: string; artwork: string; previewUrl: string | null }[];
    const tracks = uniqueTracks(rows.flatMap(row => row.previewUrl ? [{ ...row, source: 'itunes', previewUrl: row.previewUrl }] : []));
    return { total: rows.length, tracks };
  }

  private curatedDetail(theme: Theme, personal: boolean) {
    const { total, tracks } = this.curatedRecordings(theme.id, personal);
    const entry = this.themeEntry({ ...theme, track_count: total }, personal, tracks.length);
    return { entry, tracks, listing: tracks.map(s => ({ title: s.title, artist: s.artist, catalogTrackId: s.id })) };
  }

  themeDirectory(term = '') {
    const themes = this.db.prepare(this.themeQuery + ' WHERE t.listed=1 ORDER BY t.position,t.id').all() as Theme[];
    const now = Date.now();
    if (now >= this.nextDirectoryRefresh) {
      this.nextDirectoryRefresh = now + hour;
      const stale = themes.filter(t => t.selection_mode === 'chart' && now - t.checked_at >= 24 * hour);
      void Promise.allSettled(stale.map(t => this.themeTracks({ source: 'theme', kind: 'playlist', id: t.id, storefront: t.storefront })));
    }
    const personal = process.env.PLAYLIST_PERSONAL_PLAYBACK === '1';
    const search = simplified(term.normalize('NFKC')).trim().toLowerCase();
    return themes.map(t => t.selection_mode === 'curated' ? this.curatedDetail(t, personal).entry : this.themeEntry(t, personal))
      .filter(e => [e.title, e.subtitle, ...(e.artists ?? []), ...(e.tags ?? [])].some(s => s.toLowerCase().includes(search)));
  }

  async themeTracks(selection: Selection): Promise<CatalogDetail> {
    const theme = this.db.prepare(this.themeQuery + ' WHERE t.id=? AND t.storefront=?')
      .get(selection.id, selection.storefront) as Theme | undefined;
    if (!theme) throw new CatalogError('找不到这个音乐主题');
    if (theme.selection_mode === 'curated') return this.curatedDetail(theme, process.env.PLAYLIST_PERSONAL_PLAYBACK === '1');
    const stored = this.db.prepare(`SELECT s.id,s.title,s.credit AS artist,s.artwork,s.preview_url AS preview
      FROM discovery_theme_tracks t JOIN discovery_tracks s ON s.id=t.track_id AND s.storefront=t.storefront
      WHERE t.theme_id=? ORDER BY t.position`).all(theme.id) as Song[];
    let songs = stored;
    let notice: string | undefined;
    const verifySource = () => {
      if (!this.db.prepare("SELECT 1 FROM discovery_themes WHERE selection_mode='chart' AND id=? AND storefront=? AND genre_id=?")
        .get(theme.id, theme.storefront, theme.genre_id)) throw new CatalogError('这个主题的来源已更改，请重新选择');
    };
    if (!stored.length || Date.now() - theme.checked_at >= hour / 2) {
      try {
        const { feed } = await readFeed('https://itunes.apple.com/' + theme.storefront.toLowerCase()
          + '/rss/topsongs/limit=50/genre=' + theme.genre_id + '/json', songFeed);
        if (!feed.entry.length) throw new CatalogError('Apple 音乐榜单暂时没有曲目');
        if (stored.length && Date.parse(theme.updated_at) === Date.parse(feed.updated.label)) {
          verifySource();
          this.db.prepare('UPDATE discovery_themes SET checked_at=? WHERE id=?').run(Date.now(), theme.id);
        } else {
          const reps = new Map<string, string>();
          songs = feed.entry.map(e => {
            const artist = simplified(e['im:artist'].label), artistId = e['im:artist'].attributes?.href.match(/\/(\d+)(?:\?|$)/)?.[1];
            if (artistId && reps.size < 4 && !reps.has(artistId)) reps.set(artistId, artist);
            const links = Array.isArray(e.link) ? e.link : [e.link];
            return { id: e.id.attributes['im:id'], title: simplified(e['im:name'].label), artist,
              artwork: e['im:image'].at(-1)?.label ?? '', preview: links.find(l => l.attributes.type === 'audio/x-m4a')?.attributes.href ?? null };
          });
          this.transaction(() => {
            verifySource();
            const id = theme.id;
            this.db.prepare('DELETE FROM discovery_theme_tracks WHERE theme_id=?').run(id);
            const track = this.db.prepare(`INSERT INTO discovery_tracks(storefront,id,title,credit,artwork,preview_url) VALUES(?,?,?,?,?,?)
              ON CONFLICT(storefront,id) DO UPDATE SET title=excluded.title,credit=excluded.credit,artwork=excluded.artwork,preview_url=excluded.preview_url`);
            const member = this.db.prepare('INSERT INTO discovery_theme_tracks(theme_id,position,storefront,track_id) VALUES(?,?,?,?)');
            songs.forEach((s,i) => {
              track.run(theme.storefront, s.id, s.title, s.artist, s.artwork, s.preview);
              member.run(id, i, theme.storefront, s.id);
            });
            this.db.prepare('DELETE FROM discovery_theme_artists WHERE theme_id=?').run(id);
            const artist = this.db.prepare(`INSERT INTO discovery_artists(id,name) VALUES(?,?) ON CONFLICT(id)
              DO UPDATE SET name=excluded.name WHERE discovery_artists.name IS NULL`);
            const rep = this.db.prepare('INSERT INTO discovery_theme_artists(theme_id,artist_id,position) VALUES(?,?,?)');
            [...reps].forEach(([artistId,name],i) => { artist.run(artistId, name); rep.run(id, artistId, i); });
            this.db.prepare('DELETE FROM discovery_theme_credits WHERE theme_id=?').run(id);
            const credit = this.db.prepare('INSERT INTO discovery_theme_credits(theme_id,position,credit) VALUES(?,?,?)');
            [...new Set(songs.map(s => s.artist))].forEach((name,i) => credit.run(id, i, name));
            this.db.prepare('UPDATE discovery_themes SET track_count=?,updated_at=?,checked_at=? WHERE id=?')
              .run(songs.length, feed.updated.label, Date.now(), id);
            theme.track_count = songs.length;
            this.db.prepare('DELETE FROM discovery_theme_counts WHERE theme_id=?').run(id);
          });
        }
      } catch (error) {
        if (!(error instanceof CatalogError) || !stored.length) throw error;
        verifySource();
        notice = '当前显示最近保存的分类歌曲榜';
      }
    }
    const personal = process.env.PLAYLIST_PERSONAL_PLAYBACK === '1';
    const licensed = licensedPlaylistAudio(this.db);
    const tracks: Track[] = uniqueTracks(songs.flatMap(s => {
      const previewUrl = licensed[s.id] ?? matchBundledRecording(this.db, s.title, s.artist) ?? (personal ? s.preview : null);
      return previewUrl ? [{ source: 'itunes', id: s.id, title: s.title, artist: s.artist, artwork: s.artwork, previewUrl }] : [];
    }));
    this.db.prepare(`INSERT INTO discovery_theme_counts(theme_id,playback,playable_count) VALUES(?,?,?)
      ON CONFLICT(theme_id,playback) DO UPDATE SET playable_count=excluded.playable_count`)
      .run(theme.id, personal ? 'personal' : 'licensed', tracks.length);
    return { entry: this.themeEntry(theme, personal), tracks, notice,
      listing: songs.map(s => ({ title: s.title, artist: s.artist, catalogTrackId: s.id })) };
  }

  featuredArtists(region: string) {
    const rows = this.db.prepare(`SELECT a.id,a.name,a.artwork,v.storefront,v.playable_count AS playableCount
      FROM discovery_featured_artists f JOIN discovery_artists a ON a.id=f.artist_id
      LEFT JOIN discovery_artist_quiz_editions v ON v.artist_id=a.id ORDER BY f.position`).all();
    return artistEntries(rows, region, '精选歌手');
  }

  async discoverArtists(region: string) {
    const area = this.db.prepare('SELECT name,updated_at,checked_at FROM discovery_regions WHERE code=?').get(region) as
      { name: string; updated_at: string; checked_at: number } | undefined;
    if (!area) throw new CatalogError('找不到这个地区');
    let notice: string | undefined;
    if (Date.now() - area.checked_at > hour) {
      try {
        const { feed } = await readFeed('https://rss.marketingtools.apple.com/api/v2/' + region.toLowerCase()
          + '/music/most-played/50/songs.json', regionalFeed);
        if (Date.parse(area.updated_at) === Date.parse(feed.updated)) {
          this.db.prepare('UPDATE discovery_regions SET checked_at=? WHERE code=?').run(Date.now(), region);
        } else {
          const ranked = new Map<string,string>();
          for (const song of feed.results) {
            if (song.artistId && !ranked.has(song.artistId)) ranked.set(song.artistId, song.artistName);
            if (ranked.size === 12) break;
          }
          if (!ranked.size) throw new CatalogError('当前地区榜单暂时没有歌手');
          this.transaction(() => {
            this.db.prepare('DELETE FROM discovery_region_artists WHERE region=?').run(region);
            const rank = this.db.prepare('INSERT INTO discovery_region_artists(region,artist_id,position) VALUES(?,?,?)');
            const artist = this.db.prepare(`INSERT INTO discovery_artists(id,name) VALUES(?,?) ON CONFLICT(id)
              DO UPDATE SET name=excluded.name WHERE discovery_artists.name IS NULL`);
            [...ranked].forEach(([id, name], i) => { artist.run(id, name); rank.run(region, id, i); });
            area.updated_at = new Date(feed.updated).toISOString();
            this.db.prepare('UPDATE discovery_regions SET updated_at=?, checked_at=? WHERE code=?').run(area.updated_at, Date.now(), region);
          });
        }
      } catch (error) {
        if (!(error instanceof CatalogError)) throw error;
        notice = '当前显示最近保存的地区榜单';
      }
    }
    const popular = this.db.prepare(`SELECT a.id,a.name,a.artwork FROM discovery_region_artists r
      JOIN discovery_artists a ON a.id=r.artist_id WHERE r.region=? ORDER BY r.position`).all(region);
    const regions = this.db.prepare('SELECT code,name FROM discovery_regions ORDER BY position,code').all() as {code: string; name: string}[];
    return { regions, featured: this.featuredArtists(region), popular: artistEntries(popular, region, '地区热门'), updatedAt: area.updated_at,
      sourceLabel: 'Apple Music ' + area.name + '热门歌曲榜 · 按歌曲排名取首次上榜歌手', notice };
  }

  async discoverAlbums(collection: 'featured' | 'chart' = 'featured') {
    if (collection === 'featured') {
      const info = this.db.prepare('SELECT source_label,verified_at FROM discovery_quiz_collections WHERE id=?').get('classic-albums')!;
      const rows = this.db.prepare(`SELECT a.id,a.storefront,a.title,a.artist AS subtitle,a.artwork,
        a.track_count AS trackCount,c.playable_count AS playableCount
        FROM discovery_classic_albums c JOIN discovery_albums a ON a.storefront=c.storefront AND a.id=c.album_id
        ORDER BY c.position`).all() as (Album & { playableCount:number })[];
      const entries: CatalogEntry[] = rows.map(a => ({ ...a, source:'itunes', kind:'album' }));
      return { entries, sourceLabel: String(info.source_label), updatedAt: String(info.verified_at) };
    }
    const chart = this.db.prepare('SELECT * FROM discovery_album_feeds WHERE region=?').get('CN') as
      { region: string; lookup_storefront: string; source_label: string; updated_at: string; checked_at: number } | undefined;
    if (!chart) throw new CatalogError('找不到这个专辑榜单');
    let notice: string | undefined;
    if (Date.now() - chart.checked_at > hour) {
      try {
        const { feed } = await readFeed('https://rss.marketingtools.apple.com/api/v2/' + chart.region.toLowerCase() +
          '/music/most-played/50/albums.json', albumFeed);
        if (Date.parse(chart.updated_at) === Date.parse(feed.updated)) {
          this.db.prepare('UPDATE discovery_album_feeds SET checked_at=? WHERE region=?').run(Date.now(), chart.region);
        } else {
          const ranked = feed.results.filter(a => a.kind === 'albums' && !/\s[-–—]\s*(?:single|ep)\s*$/i.test(a.name));
          const params = new URLSearchParams({ id: ranked.map(a => a.id).join(','), country: chart.lookup_storefront });
          const { results } = await readFeed('https://itunes.apple.com/lookup?' + params, albumLookup);
          const counts = new Map(results.filter(a => a.collectionType === 'Album' && a.trackCount >= 4)
            .map(a => [String(a.collectionId), a.trackCount]));
          const entries: Album[] = [];
          const artistCounts = new Map<string, number>();
          for (const a of ranked) {
            const trackCount = counts.get(a.id), key = a.artistId ?? a.artistName;
            const appearances = artistCounts.get(key) ?? 0;
            if (!trackCount || appearances >= 2) continue;
            entries.push({ id: a.id, title: simplified(a.name), subtitle: simplified(a.artistName), trackCount,
              storefront: chart.lookup_storefront, artwork: a.artworkUrl100.replace(/\/100x\d+bb\./, '/600x600bb.') });
            artistCounts.set(key, appearances + 1);
            if (entries.length === 16) break;
          }
          if (!entries.length) throw new CatalogError('当前专辑榜单暂时没有专辑');
          this.transaction(() => {
            this.db.prepare('DELETE FROM discovery_album_recommendations WHERE region=?').run(chart.region);
            const album = this.db.prepare(`INSERT INTO discovery_albums(storefront,id,title,artist,artwork,track_count) VALUES(?,?,?,?,?,?)
              ON CONFLICT(storefront,id) DO UPDATE SET title=excluded.title,artist=excluded.artist,
                artwork=excluded.artwork,track_count=excluded.track_count
              WHERE NOT EXISTS (SELECT 1 FROM discovery_classic_albums c
                WHERE c.storefront=excluded.storefront AND c.album_id=excluded.id)`);
            const rank = this.db.prepare('INSERT INTO discovery_album_recommendations(region,position,storefront,album_id) VALUES(?,?,?,?)');
            entries.forEach((a, i) => { album.run(a.storefront, a.id, a.title, a.subtitle, a.artwork, a.trackCount); rank.run(chart.region, i, a.storefront, a.id); });
            chart.updated_at = new Date(feed.updated).toISOString();
            this.db.prepare('UPDATE discovery_album_feeds SET updated_at=?,checked_at=? WHERE region=?').run(chart.updated_at, Date.now(), chart.region);
          });
        }
      } catch (error) {
        if (!(error instanceof CatalogError)) throw error;
        notice = '当前显示最近保存的专辑榜单';
      }
    }
    const albums = this.db.prepare(`SELECT a.id,a.title,a.artist AS subtitle,a.artwork,a.track_count AS trackCount,a.storefront
      FROM discovery_album_recommendations r JOIN discovery_albums a ON a.id=r.album_id AND a.storefront=r.storefront
      WHERE r.region=? ORDER BY r.position`).all(chart.region) as Album[];
    const entries: CatalogEntry[] = albums.map(a => ({ ...a, source: 'itunes', kind: 'album' }));
    return { entries, sourceLabel: chart.source_label, updatedAt: chart.updated_at, notice };
  }
}
