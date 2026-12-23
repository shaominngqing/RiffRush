-- Personal imports and historical selections keep their original titles and ordered metadata.
CREATE TABLE IF NOT EXISTS profiles(uid TEXT PRIMARY KEY, nickname_key TEXT UNIQUE NOT NULL,
  nickname TEXT NOT NULL, avatar INTEGER NOT NULL, joinedAt INTEGER);
CREATE TABLE IF NOT EXISTS sessions(digest TEXT PRIMARY KEY, uid TEXT NOT NULL);

CREATE TABLE IF NOT EXISTS user_catalog_entries(
  entryKey TEXT PRIMARY KEY, source TEXT NOT NULL, storefront TEXT NOT NULL, kind TEXT NOT NULL,
  id TEXT NOT NULL, title TEXT NOT NULL, subtitle TEXT NOT NULL, artwork TEXT, sourceLabel TEXT,
  trackCount INTEGER, recognizedCount INTEGER, playableCount INTEGER, personalPlayback INTEGER, published INTEGER,
  hasTags INTEGER NOT NULL, hasArtists INTEGER NOT NULL, hasPortraits INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS user_entry_tags(entryKey TEXT REFERENCES user_catalog_entries ON DELETE CASCADE,
  position INTEGER, tag TEXT NOT NULL, PRIMARY KEY(entryKey,position));
CREATE TABLE IF NOT EXISTS user_entry_artists(entryKey TEXT REFERENCES user_catalog_entries ON DELETE CASCADE,
  position INTEGER, name TEXT NOT NULL, PRIMARY KEY(entryKey,position));
CREATE TABLE IF NOT EXISTS user_entry_portraits(entryKey TEXT REFERENCES user_catalog_entries ON DELETE CASCADE,
  position INTEGER, name TEXT NOT NULL, artwork TEXT NOT NULL, PRIMARY KEY(entryKey,position));
CREATE TABLE IF NOT EXISTS playlist_imports(uid TEXT, id TEXT, entryKey TEXT NOT NULL REFERENCES user_catalog_entries,
  published INTEGER NOT NULL, updatedAt INTEGER NOT NULL, PRIMARY KEY(uid,id));

CREATE TABLE IF NOT EXISTS rooms(id TEXT PRIMARY KEY, code TEXT, host TEXT NOT NULL,
  entryKey TEXT NOT NULL REFERENCES user_catalog_entries, phase TEXT NOT NULL, qIndex INTEGER NOT NULL,
  startsAt INTEGER NOT NULL, deadline INTEGER NOT NULL, changedAt INTEGER NOT NULL, persisted INTEGER NOT NULL,
  saveError INTEGER NOT NULL, mode TEXT NOT NULL, clipSeconds INTEGER NOT NULL, classicVersion INTEGER,
  createdAt INTEGER, instantFeedback INTEGER, message TEXT, hasRounds INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS room_players(roomId TEXT REFERENCES rooms ON DELETE CASCADE, position INTEGER,
  uid TEXT NOT NULL, nickname TEXT NOT NULL, avatar INTEGER NOT NULL, joinedAt INTEGER, streak INTEGER,
  ready INTEGER NOT NULL, loaded INTEGER NOT NULL, buffered INTEGER, score REAL NOT NULL, correct INTEGER NOT NULL,
  elapsed INTEGER NOT NULL, correctElapsed INTEGER NOT NULL, choice INTEGER, answered INTEGER NOT NULL,
  awardElapsed INTEGER, awardBase REAL, awardCombo INTEGER, awardPerfect INTEGER, PRIMARY KEY(roomId,position));
CREATE INDEX IF NOT EXISTS room_players_by_uid ON room_players(uid,roomId);
CREATE TABLE IF NOT EXISTS room_audio_pool(roomId TEXT PRIMARY KEY REFERENCES rooms ON DELETE CASCADE, revision INTEGER NOT NULL, reserve TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS room_questions(roomId TEXT REFERENCES rooms ON DELETE CASCADE, position INTEGER,
  source TEXT NOT NULL, trackId TEXT NOT NULL, title TEXT NOT NULL, artist TEXT NOT NULL, artwork TEXT NOT NULL,
  previewUrl TEXT NOT NULL, correct INTEGER NOT NULL, PRIMARY KEY(roomId,position));
CREATE TABLE IF NOT EXISTS room_clip_starts(roomId TEXT NOT NULL, position INTEGER NOT NULL,
  startMs INTEGER CHECK(startMs>=0), PRIMARY KEY(roomId,position),
  FOREIGN KEY(roomId,position) REFERENCES room_questions ON DELETE CASCADE);
CREATE TABLE IF NOT EXISTS room_options(roomId TEXT, question INTEGER, position INTEGER, title TEXT NOT NULL, artwork TEXT, artist TEXT,
  PRIMARY KEY(roomId,question,position), FOREIGN KEY(roomId,question) REFERENCES room_questions ON DELETE CASCADE);
CREATE TABLE IF NOT EXISTS room_round_players(roomId TEXT REFERENCES rooms ON DELETE CASCADE, uid TEXT,
  PRIMARY KEY(roomId,uid));
CREATE TABLE IF NOT EXISTS room_rounds(roomId TEXT, uid TEXT, position INTEGER, title TEXT NOT NULL,
  outcome TEXT NOT NULL, elapsed INTEGER NOT NULL, PRIMARY KEY(roomId,uid,position),
  FOREIGN KEY(roomId,uid) REFERENCES room_round_players ON DELETE CASCADE);
CREATE TABLE IF NOT EXISTS artist_plays(gameId TEXT PRIMARY KEY, entryKey TEXT NOT NULL REFERENCES user_catalog_entries,
  finishedAt INTEGER NOT NULL);

CREATE TABLE IF NOT EXISTS score_results(resultId INTEGER PRIMARY KEY, gameId TEXT NOT NULL, uid TEXT NOT NULL,
  nickname TEXT NOT NULL, avatar INTEGER NOT NULL, joinedAt INTEGER, rules TEXT, scope TEXT NOT NULL,
  questions INTEGER, score REAL NOT NULL, correct INTEGER NOT NULL, elapsed INTEGER NOT NULL, finishedAt INTEGER NOT NULL,
  setTitle TEXT, gameCreatedAt INTEGER, hasRounds INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS score_identity ON score_results(gameId,uid);
CREATE TABLE IF NOT EXISTS score_rounds(resultId INTEGER REFERENCES score_results ON DELETE CASCADE, position INTEGER,
  title TEXT NOT NULL, outcome TEXT NOT NULL, elapsed INTEGER NOT NULL, PRIMARY KEY(resultId,position));
CREATE TABLE IF NOT EXISTS games(gameId TEXT, uid TEXT, resultId INTEGER NOT NULL REFERENCES score_results,
  PRIMARY KEY(gameId,uid));
CREATE TABLE IF NOT EXISTS leaderboard(board TEXT, uid TEXT, resultId INTEGER NOT NULL REFERENCES score_results,
  PRIMARY KEY(board,uid));
CREATE INDEX IF NOT EXISTS game_result ON games(resultId);
CREATE INDEX IF NOT EXISTS leaderboard_result ON leaderboard(resultId);
CREATE TABLE IF NOT EXISTS local_store_migrations(name TEXT PRIMARY KEY);

CREATE TABLE IF NOT EXISTS run_standings(
  gameId TEXT NOT NULL, uid TEXT NOT NULL, previousScore REAL, previousRank INTEGER,
  rank INTEGER NOT NULL, personalBest INTEGER NOT NULL, opponents INTEGER NOT NULL, beaten INTEGER NOT NULL,
  PRIMARY KEY(gameId,uid), FOREIGN KEY(gameId,uid) REFERENCES games(gameId,uid));
