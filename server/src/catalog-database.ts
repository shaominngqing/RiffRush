import { readFileSync } from 'node:fs';
import type { DatabaseSync } from 'node:sqlite';
import { importLegacyLicensedAudio } from './playlists.js';

export function initializeMusicCatalog(db: DatabaseSync) {
  db.exec('BEGIN IMMEDIATE');
  try {
    db.exec('CREATE TABLE IF NOT EXISTS catalog_migrations (name TEXT PRIMARY KEY)');
    const applied = db.prepare('SELECT 1 FROM catalog_migrations WHERE name = ?');
    const mark = db.prepare('INSERT INTO catalog_migrations (name) VALUES (?)');
    for (const name of [
      'studio', 'discovery', 'search-suggestions', 'import-tracks', 'nicknames',
      'quiz-themes', 'quiz-sinophone', 'quiz-global', 'quiz-hiphop', 'quiz-artists-albums',
      'quiz-xu-song', 'quiz-expand-asia-animation', 'quiz-expand-west', 'quiz-expand-sinophone', 'client-content',
    ]) {
      if (applied.get(name)) continue;
      db.exec(readFileSync(new URL(`../sql/${name}.sql`, import.meta.url), 'utf8'));
      mark.run(name);
    }
    const legacyAudio = process.env.PLAYLIST_LICENSED_AUDIO;
    if (legacyAudio && !applied.get('legacy-licensed-audio')) {
      importLegacyLicensedAudio(db, legacyAudio);
      mark.run('legacy-licensed-audio');
    }
    db.exec('COMMIT');
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
}
