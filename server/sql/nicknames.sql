CREATE TABLE nickname_terms (
  kind TEXT NOT NULL CHECK (kind IN ('theme','music','place')),
  term TEXT NOT NULL,
  PRIMARY KEY (kind, term)
);

INSERT INTO nickname_terms (kind, term) VALUES
  ('theme', '橘子'), ('theme', '海盐'), ('theme', '晚风'), ('theme', '月光'),
  ('theme', '青柠'), ('theme', '草莓'), ('theme', '薄荷'), ('theme', '山茶'),
  ('theme', '栗子'), ('theme', '桃子'), ('theme', '柚子'), ('theme', '松果'),
  ('theme', '椰子'), ('theme', '泡芙'), ('theme', '栀子'), ('theme', '乌梅'),
  ('theme', '芋泥'), ('theme', '云朵'), ('theme', '日落'), ('theme', '晴空'),
  ('theme', '海浪'), ('theme', '流星'), ('theme', '星河'), ('theme', '星光'),
  ('theme', '夏夜'), ('theme', '春雨'), ('theme', '秋叶'), ('theme', '冬雪'),
  ('theme', '晨雾'), ('theme', '灯塔'), ('theme', '海岛'), ('theme', '银河'),
  ('theme', '琥珀'), ('theme', '小麦'), ('theme', '蜜桃'), ('theme', '山雀'),
  ('music', '电台'), ('music', '鼓手'), ('music', '贝斯手'), ('music', '吉他手'),
  ('music', '琴师'), ('music', '乐手'), ('music', '歌手'), ('music', '指挥'),
  ('music', '主唱'), ('music', '乐队'), ('music', '唱片'), ('music', '八音盒'),
  ('music', '节拍'), ('music', '回声'), ('music', '和弦'), ('music', '圆舞曲'),
  ('music', '小夜曲'), ('music', '序曲'), ('music', '随想曲'), ('music', '留声机'),
  ('music', '口琴'), ('music', '风铃'),
  ('place', '海边'), ('place', '山间'), ('place', '屋顶'), ('place', '街角'),
  ('place', '林间'), ('place', '窗边'), ('place', '河畔'), ('place', '湖畔');
