-- Present only after an owner has imported a track listing.
CREATE TABLE playlist_import_tracklists (
  uid TEXT NOT NULL,
  playlist_id TEXT NOT NULL,
  personal_playback INTEGER NOT NULL CHECK (personal_playback IN (0,1)),
  notice TEXT,
  PRIMARY KEY (uid, playlist_id),
  FOREIGN KEY (uid, playlist_id) REFERENCES playlist_imports(uid, id) ON DELETE CASCADE
);

CREATE TABLE playlist_import_tracks (
  uid TEXT NOT NULL,
  playlist_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  source_track_id TEXT,
  title TEXT NOT NULL,
  artist TEXT NOT NULL,
  catalog_track_id TEXT,
  PRIMARY KEY (uid, playlist_id, position),
  FOREIGN KEY (uid, playlist_id) REFERENCES playlist_import_tracklists(uid, playlist_id) ON DELETE CASCADE
);

CREATE TABLE playlist_import_recordings (
  uid TEXT NOT NULL,
  playlist_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  source TEXT NOT NULL,
  recording_id TEXT NOT NULL,
  artwork TEXT NOT NULL,
  audio_uri TEXT NOT NULL,
  PRIMARY KEY (uid, playlist_id, position),
  FOREIGN KEY (uid, playlist_id, position) REFERENCES playlist_import_tracks(uid, playlist_id, position) ON DELETE CASCADE
);
