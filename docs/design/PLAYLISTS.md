# 歌单与排行榜体验版

## 游戏入口与发现

MeloClash 的公开说明将歌手挑战和主题歌单作为选曲入口，示例包括流行、摇滚、说唱、电子。其团队介绍过针对猜歌优化主题歌单，公开说明没有指明截图中各歌单的原始供应商。[官方应用说明](https://play.google.com/store/apps/details?id=com.meloclash.twa) · [官方玩法介绍](https://meloclash.com/blog/fr/organiser-blind-test-soiree)

首页保留磁带封面、搜索和好友对战。底部「发现」提供歌单、歌手和专辑三个入口，「我的歌单」可查看收藏和导入。歌手、专辑和歌单详情均按顺序直接列出所有可出题的歌曲，曲目行显示序号、歌名和歌手。

歌单按听众熟悉的曲目选编。「KTV 对唱」收录双人合唱录音，「日漫片头曲」收录动画的片头歌，「千禧年欧美电台」收录 2000 至 2009 年的流行单曲。一张题单可以同时归入多个分类，例如从「日韩」或「影视动漫」都能找到「日漫片头曲」。歌单可按名字和艺人搜索，卡片数字是当前模式下能出题的不同歌名数。每局的答案和干扰选项都来自所选歌单。

重玩同一张歌单时，优先从玩家还没听过的题目里随机抽歌。剩余歌曲不足一局时，按上次播放时间从最早的补齐。抽题复用对局里保存的曲目和进度，退出时尚未播到的题目仍算新题。经典和片段模式共享同一份歌单的记录。好友房以开房玩家的记录选题。

每次开局会按题目时长在试听中随机选段，优先挑开头清晰、整段持续有声的位置。重播沿用本题的起点。新版好友房把每题的起点保存在服务端，所有玩家共用。加入旧版创建的房间时沿用旧版选段方式。

歌手页可从精选歌手、地区热门、搜索和随机入口开始挑战。专辑页默认展示精选完整专辑。歌手和专辑各自记录可打开挑战的 Apple 目录地区。地区热门歌手和可单独查询的热门专辑榜随 Apple 更新。主题封面使用 RiffRush 自制插画，位于 `mobile/assets/theme_art/` 和 `mobile/assets/playlist_art/`。

## 维护服务端目录

服务端在 `SQLITE_PATH` 指定的 SQLite 库中管理目录。每份种子迁移首次运行时写入数据，后续增删和调整顺序可以直接改表。精选歌单使用固定录音 ID。Apple 分类榜更新时，这些题单的曲目顺序和成员保持稳定。先前收藏过的分类榜仍可用原 ID 打开。

| 内容 | 主要维护表 |
| --- | --- |
| 题单名称、简介、封面、上架状态、顺序 | `discovery_themes` |
| 听众分类和一张题单所属的分类 | `discovery_audiences`、`discovery_theme_audiences` |
| 题单曲序、Apple 录音和艺人搜索名 | `discovery_theme_tracks`、`discovery_tracks`、`discovery_theme_credits` |
| 歌手资料、精选顺序和挑战所用地区 | `discovery_artists`、`discovery_featured_artists`、`discovery_artist_quiz_editions` |
| 精选专辑和地区热门专辑 | `discovery_classic_albums`、`discovery_album_recommendations` |
| 地区热门歌手 | `discovery_region_artists` |
| 早期内置歌单、曲序和录音 | `classic_playlists`、`classic_playlist_tracks`、`studio_recordings` |
| 搜索页推荐词 | `search_suggestions` |

例如，下面两条查询分别列出当前上架歌单和「千禧年华语 MP3」收录的录音。

```sql
SELECT id, title, position FROM discovery_themes WHERE listed = 1 ORDER BY position, id;
SELECT s.title, s.credit FROM discovery_theme_tracks t
JOIN discovery_tracks s ON (s.storefront, s.id) = (t.storefront, t.track_id)
WHERE t.theme_id = 'quiz-mp3' ORDER BY t.position;
```

用户的收藏和最近玩过保存在设备本地。

## 网易云歌单导入

「我的歌单」保留网易云分享链接导入，包括创建者、封面和曲目顺序。重复导入刷新个人记录。读取本人导入或过去收藏的网易云歌单时会请求原歌单，公开主题浏览、歌手推荐和歌单搜索使用各自的发现目录。

导入的歌曲通过首页同一套 iTunes 目录按歌名和歌手识别。服务端兼容简繁体、电影片尾曲等用途标注，保留 Live、Remix 等版本信息。卡片、详情和曲目列表只展示去重后可出题的歌曲。本机自玩配置会使用匹配录音的试听地址。指定录音维护在 `licensed_track_audio(source, track_id, audio_url)`，旧环境变量 `PLAYLIST_LICENSED_AUDIO` 支持一次性导入。每局最多十题，歌单至少需要四首不同答案。

个人导入记录按游客和歌单 ID 保存。曲目顺序、目录匹配和可用录音分别存表。旧版只保存了歌单摘要，在该用户下次成功读取完整歌单或重新导入时补齐曲目。本机自玩时，用户可以在上游目录暂时不可用期间使用上次成功保存的曲目。

## 排行榜

| 入口 | 收录的玩家成绩 |
| --- | --- |
| 综合榜 | 所有完成十题的经典抢答，包括歌单 |
| 歌手榜单 | 所有歌手专场的经典抢答 |
| 专辑榜单 | 所有专辑专场的经典抢答，含短专辑 |
| 歌单榜单 | 各来源歌单完成十题的经典抢答 |

总榜支持全部时间、本周和今日，按 UTC+8 零点和周一零点切分。每位玩家在当前范围和时段内只保留最佳单局，同分时用时短者优先，再按完成时间排序。点「找专场」可搜索并进入具体歌手、专辑或歌单，切换和清除专场时保留所选时段。

「我的排名」与列表使用相同的筛选条件。总榜每次加载 24 人，「定位到我」会直接跳到我的名次。成绩行可查看逐题详情，并从汇总榜进入这条成绩所属的专场。

歌手、专辑和歌单详情各自展示本专场的经典抢答榜。结算页也进入本专场，展示前三名和自己的正式名次。完整榜单按 50 人分页，支持定位到自己和查看最佳单局的逐题详情。歌手和专辑按各自的经典题量收录，歌单需要完成十题。来源、地区、类型和目录 ID 共同确定专场。

结算卡显示本局得分，与结算前的个人最佳比较。首次上榜展示名次，刷新最佳展示提升分数，低于最佳展示分差。同分时以用时区分。至少有十位对手时显示本局分数严格超过了多少位对手的专场最佳，更小的榜单只显示参与人数。以上比较随本局保存，榜单上的最佳记录则随新挑战更新。旧歌单按可核实的十题经典成绩补录。片段猜歌只展示本局成绩与回顾。历史经典专场成绩可以进入汇总榜，无需重新挑战。此前版本留下的历史片段分数不在公开榜单返回。

## 运行本地体验版

本地网页用于体验 Flutter 手机界面。在桌面浏览器中居中显示 390 × 844 的视口，窗口更窄或更矮时按可用空间收缩。

本机自玩时，歌单会使用首页同一来源的 iTunes 试听片段，已有的专用录音优先。在仓库根目录执行，分别保持 API 和静态网页服务运行。

```sh
mkdir -p artifacts/playlist-explore
npm --prefix server run build
PLAYLIST_PERSONAL_PLAYBACK=1 APP_MODE=self-hosted PORT=18468 SQLITE_PATH=artifacts/playlist-explore/local.sqlite ALLOWED_ORIGINS=http://127.0.0.1:18469,http://localhost:18469 node server/dist/index.js
```

```sh
(cd mobile && flutter build web --no-web-resources-cdn --dart-define=API_BASE_URL=http://127.0.0.1:18468 --output="$PWD/../artifacts/discovery-hub/web")
python3 scripts/serve-web-preview.py artifacts/discovery-hub/web
```

Android USB 体验包使用独立应用 ID。在 `mobile/` 中用 `RIFFRUSH_PLAYLIST_PREVIEW=1 flutter build apk --release --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:18468` 构建，再通过 `adb reverse tcp:18468 tcp:18468` 连接本地 API。
