ALTER TABLE discovery_themes ADD COLUMN selection_mode TEXT NOT NULL DEFAULT 'chart'
  CHECK (selection_mode IN ('chart','curated'));
ALTER TABLE discovery_themes ADD COLUMN listed INTEGER NOT NULL DEFAULT 1 CHECK (listed IN (0,1));

CREATE TABLE discovery_audiences (
  id TEXT PRIMARY KEY, title TEXT NOT NULL UNIQUE, position INTEGER NOT NULL
);
CREATE TABLE discovery_theme_audiences (
  theme_id TEXT NOT NULL REFERENCES discovery_themes(id) ON DELETE CASCADE,
  audience_id TEXT NOT NULL REFERENCES discovery_audiences(id) ON DELETE CASCADE,
  PRIMARY KEY(theme_id,audience_id)
);
INSERT INTO discovery_audiences(id,title,position) VALUES
  ('zh','华语',1), ('west','欧美',2), ('asia','日韩',3), ('screen','影视动漫',4);

-- Keep previously saved chart selections available through their original IDs.
UPDATE discovery_themes SET listed=0 WHERE id IN
  ('mandopop','cantopop','soundtrack','anime','kpop','jpop','pop','rock','hiphop','electronic','rnb','jazz','country','classical');

UPDATE OR IGNORE search_suggestions SET term='KTV' WHERE kind='all' AND term='国语流行';
UPDATE OR IGNORE search_suggestions SET term='KTV' WHERE kind='playlist' AND term='华语';
