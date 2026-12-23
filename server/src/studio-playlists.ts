import type { DatabaseSync } from 'node:sqlite';
import type { Track } from './catalog.js';

export function matchBundledRecording(db: DatabaseSync, title: string, artist: string): string | undefined {
  const row = db.prepare(`SELECT r.audio_uri FROM studio_recording_matches m
    JOIN studio_recordings r ON r.id=m.recording_id WHERE m.artist=? AND m.title=?`)
    .get(artist.trim(), title.trim());
  return row?.audio_uri as string | undefined;
}

export function studioTracks(db: DatabaseSync, playlistKey: number): Track[] {
  const rows = db.prepare(`SELECT r.id, r.title, r.artist, r.audio_uri FROM classic_playlist_tracks t
    JOIN studio_recordings r ON r.id=t.recording_id WHERE t.playlist_key=? ORDER BY t.position`).all(playlistKey);
  return rows.map(row => ({
    source: 'studio', id: String(row.id), title: String(row.title), artist: String(row.artist),
    artwork: '', previewUrl: String(row.audio_uri),
  }));
}
