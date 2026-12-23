import type { DatabaseSync } from 'node:sqlite';
import { selectionSchema } from './catalog.js';

// Published board keys retain their original storefront, including sets no longer featured.
export function rankingDirectory(db: DatabaseSync, uid: string, version: string, kind: string, term: string) {
  const rows = db.prepare(`WITH played AS (
    SELECT r.scope,coalesce(e.title,r.setTitle) title,coalesce(e.subtitle,'') subtitle,e.artwork,max(r.finishedAt) lastPlayed
    FROM leaderboard l JOIN score_results r USING(resultId)
    LEFT JOIN user_catalog_entries e ON e.entryKey='room:'||r.gameId
    WHERE l.board GLOB ? GROUP BY l.board
  ), candidates(scope,title,subtitle,artwork,priority) AS (
    SELECT scope,title,subtitle,artwork,0 FROM played
    UNION ALL SELECT e.source||':'||e.storefront||':'||e.kind||':'||e.id,e.title,e.subtitle,e.artwork,1
      FROM playlist_imports i JOIN user_catalog_entries e USING(entryKey) WHERE i.uid=?
    UNION ALL SELECT 'itunes:'||v.storefront||':artist:'||a.id,a.name,'歌手专场',a.artwork,2
      FROM discovery_artists a JOIN discovery_artist_quiz_editions v ON v.artist_id=a.id
    UNION ALL SELECT 'itunes:'||storefront||':album:'||id,title,artist,artwork,2 FROM discovery_albums
    UNION ALL SELECT source||':'||storefront||':playlist:'||external_id,title,subtitle,artwork,3 FROM classic_playlists
    UNION ALL SELECT 'theme:'||storefront||':playlist:'||id,title,description,artwork,2 FROM discovery_themes WHERE listed=1
  ), matching AS (
    SELECT *, row_number() OVER(PARTITION BY scope ORDER BY priority,artwork IS NULL) AS choice
    FROM candidates WHERE title IS NOT NULL AND (instr(lower(title),lower(?)) OR instr(lower(subtitle),lower(?)))
      AND (?='global' OR instr(scope,':'||?||':')>0)
  ), ordered AS (
    SELECT *, row_number() OVER(PARTITION BY CASE WHEN instr(scope,':artist:') THEN 'artist'
      WHEN instr(scope,':album:') THEN 'album' ELSE 'playlist' END
      ORDER BY lower(title)<>lower(?),priority,title,scope) AS position
    FROM matching WHERE choice=1
  ) SELECT scope,title,subtitle,artwork FROM ordered ORDER BY position,priority,title,scope LIMIT 48`)
    .all('classic-v'+version+':*:*:*:*:all', uid, term, term, kind, kind, term);
  return rows.flatMap(row => {
    const [source, storefront, kind, id] = String(row.scope).split(':');
    const entry = selectionSchema.safeParse({source, storefront, kind, id});
    return entry.success ? [{...entry.data, title:String(row.title), subtitle:String(row.subtitle), ...(row.artwork ? {artwork:String(row.artwork)} : {})}] : [];
  });
}
