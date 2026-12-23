import type { DatabaseSync } from 'node:sqlite';
import type { CatalogDetail, Track } from './catalog.js';

// The caller also saves the owner's playlist metadata in this transaction.
export function saveImportedTracks(db: DatabaseSync, uid: string, playlistId: string, detail: CatalogDetail) {
  if (!detail.listing) return;
  db.prepare('DELETE FROM playlist_import_tracklists WHERE uid=? AND playlist_id=?').run(uid, playlistId);
  db.prepare(`INSERT INTO playlist_import_tracklists (uid,playlist_id,personal_playback,notice)
    VALUES (?,?,?,?)`).run(uid, playlistId, Number(detail.entry.personalPlayback === true), detail.notice ?? null);

  const addTrack = db.prepare(`INSERT INTO playlist_import_tracks
    (uid,playlist_id,position,source_track_id,title,artist,catalog_track_id) VALUES (?,?,?,?,?,?,?)`);
  const addRecording = db.prepare(`INSERT INTO playlist_import_recordings
    (uid,playlist_id,position,source,recording_id,artwork,audio_uri) VALUES (?,?,?,?,?,?,?)`);
  const playable = new Map(detail.tracks.map(track => [track.id, track]));
  for (const [index, song] of detail.listing.entries()) {
    const position = index + 1;
    addTrack.run(uid, playlistId, position, song.id ?? null, song.title, song.artist, song.catalogTrackId ?? null);
    const track = song.id && playable.get(song.id);
    if (track) {
      addRecording.run(uid, playlistId, position, track.source, track.id, track.artwork, track.previewUrl);
      playable.delete(track.id);
    }
  }
}

export function readImportedTracks(db: DatabaseSync, uid: string, playlistId: string, personalPlayback: boolean) {
  const snapshot = db.prepare('SELECT notice FROM playlist_import_tracklists WHERE uid=? AND playlist_id=?').get(uid, playlistId);
  if (!snapshot) return undefined;
  const rows = db.prepare(`SELECT t.source_track_id, t.title, t.artist, t.catalog_track_id,
      r.source, r.recording_id, r.artwork, r.audio_uri FROM playlist_import_tracks t
    JOIN playlist_import_tracklists l USING (uid, playlist_id)
    LEFT JOIN playlist_import_recordings r ON r.uid=t.uid AND r.playlist_id=t.playlist_id
      AND r.position=t.position AND l.personal_playback=?
    WHERE t.uid=? AND t.playlist_id=? ORDER BY t.position`).all(Number(personalPlayback), uid, playlistId);

  const listing: NonNullable<CatalogDetail['listing']> = [];
  const tracks: Track[] = [];
  for (const row of rows) {
    const title = String(row.title), artist = String(row.artist);
    listing.push({ title, artist, ...(row.source_track_id === null ? {} : { id: String(row.source_track_id) }),
      ...(row.catalog_track_id === null ? {} : { catalogTrackId: String(row.catalog_track_id) }) });
    if (row.audio_uri !== null) tracks.push({ source: String(row.source), id: String(row.recording_id),
      title, artist, artwork: String(row.artwork), previewUrl: String(row.audio_uri) });
  }
  return { listing, tracks, ...(snapshot.notice === null ? {} : { notice: String(snapshot.notice) }) };
}
