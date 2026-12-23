CREATE TABLE client_content_settings (
  id INTEGER PRIMARY KEY CHECK(id=1), settings TEXT NOT NULL
);
INSERT INTO client_content_settings VALUES (1,
  '{"homeBadge":"BEAT MATCH · 听歌抢答","homeTitle":"听一段，猜歌名","homeSubtitle":"选一个专场，独自挑战或和好友一起猜。","homeArtwork":"","searchHint":"搜歌手、专辑、歌单或歌名","defaultTab":"playlists","artistRegion":"CN","chineseMarket":"HK","otherMarket":"US","defaultMode":"classic","clipSeconds":3,"boardScope":"global","boardPeriod":"all","searchGroupLimit":5,"searchResultLimit":40}');
CREATE TABLE client_playlist_slots (
  slot TEXT NOT NULL CHECK(slot IN ('home','search')), position INTEGER NOT NULL,
  theme_id TEXT NOT NULL REFERENCES discovery_themes(id) ON DELETE CASCADE,
  PRIMARY KEY(slot,position), UNIQUE(slot,theme_id)
);
INSERT INTO client_playlist_slots SELECT 'home',row_number() OVER(ORDER BY position,id),id
  FROM discovery_themes WHERE listed=1 ORDER BY position,id LIMIT 4;
INSERT INTO client_playlist_slots SELECT 'search',row_number() OVER(ORDER BY position,id),id
  FROM discovery_themes WHERE listed=1 ORDER BY position,id LIMIT 6;

-- Keep the verified edition available when an editor removes an album from the shelf.
CREATE TABLE discovery_album_quiz_editions (
  storefront TEXT NOT NULL, album_id TEXT NOT NULL, playable_count INTEGER NOT NULL,
  PRIMARY KEY(storefront,album_id),
  FOREIGN KEY(storefront,album_id) REFERENCES discovery_albums(storefront,id) ON DELETE CASCADE
);
INSERT INTO discovery_album_quiz_editions SELECT storefront,album_id,playable_count FROM discovery_classic_albums;
