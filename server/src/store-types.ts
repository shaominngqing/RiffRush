import type { CatalogDetail, CatalogEntry } from './catalog.js';

export const avatarCount = 24;
export type Profile = { uid: string; nickname: string; avatar: number; joinedAt?: number };
export type RoundResult = { title: string; outcome: 'hit' | 'miss' | 'timeout' | 'skip'; elapsed: number };
export type Score = Profile & { rounds?: RoundResult[]; setTitle?: string; gameCreatedAt?: number; rules?: 'classic-v2' | 'classic-v3' | `snippet-v1-${number}`; gameId: string; scope: string; questions?: number; score: number; correct: number; elapsed: number; finishedAt: number };
export type BoardEntry = Score & { board: string };
export type RunStanding = {
  previousScore: number | null; previousRank: number | null; rank: number;
  personalBest: boolean; opponents: number; beaten: number;
};
export function periods(now: number) {
  const d = new Date(now + 8 * 3600000);
  const day = d.toISOString().slice(0, 10);
  const weekday = (d.getUTCDay() + 6) % 7;
  d.setUTCDate(d.getUTCDate() - weekday);
  return ['all', `day:${day}`, `week:${d.toISOString().slice(0, 10)}`];
}
export function compare(a: Pick<Score, 'score' | 'elapsed' | 'finishedAt' | 'uid'>, b: Pick<Score, 'score' | 'elapsed' | 'finishedAt' | 'uid'>) { return b.score - a.score || a.elapsed - b.elapsed || a.finishedAt - b.finishedAt || a.uid.localeCompare(b.uid); }
// Short albums still compete on the album board; the overall board compares ten-question runs.
export function rankedScopes(score: Score): string[] {
  if (score.rules?.startsWith('snippet')) return [];
  const scopes = score.scope.includes(':playlist:') && score.questions !== 10 ? [] : [score.scope];
  if ((score.questions ?? 10) === 10) scopes.push('global');
  return scopes;
}

export interface Store {
  playlistLastPlayed(uid: string, entry: CatalogEntry): Map<string, number>;
  playlists(uid: string): CatalogEntry[];
  savePlaylist(uid: string, entry: CatalogEntry, published?: boolean, detail?: CatalogDetail): Promise<CatalogEntry>;
  profile(uid: string): Promise<Profile>;
  saveProfile(profile: Profile): Promise<void>;
  saveScores(scores: Score[], entry?: CatalogEntry): Promise<void>;
  standing(gameId: string, uid: string): RunStanding | undefined;
  popularArtists(): CatalogEntry[];
  board(key: string, uid: string, offset?: number, limit?: number): Promise<{ total: number; entries: (BoardEntry & { rank: number })[]; mine: (BoardEntry & { rank: number }) | null }>;
}
