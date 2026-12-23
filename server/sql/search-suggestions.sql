CREATE TABLE search_suggestions (
  kind TEXT NOT NULL,
  term TEXT NOT NULL,
  position INTEGER NOT NULL,
  PRIMARY KEY (kind, term),
  UNIQUE (kind, position)
);

INSERT INTO search_suggestions (kind, term, position) VALUES
  ('all', '孙燕姿', 1), ('all', '范特西', 2), ('all', '晴天', 3), ('all', '国语流行', 4),
  ('artist', '孙燕姿', 1), ('artist', 'Bruno Mars', 2), ('artist', '王菲', 3),
  ('album', '范特西', 1), ('album', 'Abbey Road', 2), ('album', '25', 3),
  ('playlist', '华语', 1), ('playlist', '粤语', 2), ('playlist', '影视', 3);
