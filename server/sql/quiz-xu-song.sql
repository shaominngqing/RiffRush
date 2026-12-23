-- Verified Apple Taiwan artist and original album editions.
INSERT INTO discovery_artists(id,name,artwork) VALUES
  ('601736777','许嵩','https://is1-ssl.mzstatic.com/image/thumb/Features211/v4/11/cd/50/11cd50c0-a7d3-11ce-4357-a90ad6a2d170/mzl.smtabbbu.jpg/400x400bb.jpg')
ON CONFLICT(id) DO UPDATE SET
  name=coalesce(discovery_artists.name,excluded.name),
  artwork=coalesce(discovery_artists.artwork,excluded.artwork);

INSERT INTO discovery_artist_quiz_editions(artist_id,storefront,playable_count,verified_at)
VALUES('601736777','TW',149,'2026-11-26T02:34:28+00:00') ON CONFLICT(artist_id) DO NOTHING;
INSERT INTO discovery_featured_artists(artist_id,position)
SELECT '601736777',coalesce(min(position),1)-1 FROM discovery_featured_artists WHERE true
ON CONFLICT(artist_id) DO NOTHING;

INSERT INTO discovery_albums(storefront,id,title,artist,artwork,track_count) VALUES
  ('TW','1071359379','自定义','许嵩','https://is1-ssl.mzstatic.com/image/thumb/Music69/v4/ae/fe/97/aefe975b-08f9-4bdb-d05a-491ade09a926/dj.emhqpwbp.jpg/600x600bb.jpg',9),
  ('TW','1071376643','寻雾启示','许嵩','https://is1-ssl.mzstatic.com/image/thumb/Music124/v4/58/4a/68/584a681d-21b9-5ff9-07f4-e75a8592ad67/dj.jryuwmql.jpg/600x600bb.jpg',9),
  ('TW','964698411','苏格拉没有底','许嵩','https://is1-ssl.mzstatic.com/image/thumb/Music3/v4/95/22/0e/95220ee4-412c-fdbf-cde2-16ba7e26af19/sugelameiyoudi.jpg/600x600bb.jpg',10)
ON CONFLICT(storefront,id) DO NOTHING;

INSERT INTO discovery_classic_albums(storefront,album_id,position,playable_count)
SELECT 'TW','1071359379',coalesce(min(position),1)-1,9 FROM discovery_classic_albums WHERE true
ON CONFLICT(storefront,album_id) DO NOTHING;

INSERT INTO discovery_classic_albums(storefront,album_id,position,playable_count)
SELECT 'TW','1071376643',coalesce(max(position),-1)+1,9 FROM discovery_classic_albums WHERE true
ON CONFLICT(storefront,album_id) DO NOTHING;

INSERT INTO discovery_classic_albums(storefront,album_id,position,playable_count)
SELECT 'TW','964698411',coalesce(max(position),-1)+1,10 FROM discovery_classic_albums WHERE true
ON CONFLICT(storefront,album_id) DO NOTHING;

UPDATE discovery_quiz_collections SET verified_at='2026-11-26T02:34:28+00:00' WHERE id='classic-albums';
