# RiffRush 客户端内容配置与接入

Flutter 客户端和独立 Vue 网页版共用同一游戏服务的内容配置。管理员保存后，配置和推荐写入游戏服务的 SQLite。后台入口为 `/api/admin/`。以下游戏接口路径相对于现有 API 基址。

## 按客户端入口核对

| 玩家入口 | 数据接口与客户端行为 | 后台位置 |
| --- | --- | --- |
| 首页 | `GET /catalog/client-config` 提供徽标、标题、副标题、封面及搜索提示。封面留空或加载失败时显示内置主视觉 | 客户端配置 |
| 首页和搜索页的精选歌单 | 将 `placements.home`、`placements.search` 分别关联到 `GET /catalog/playlists` 的 `entries[].id`，按各自顺序展示。已撤下的 ID 会被跳过，清空某个推荐位即隐藏该区块 | 客户端配置 → 首页精选歌单、搜索空页面歌单 |
| 搜索推荐和历史 | `GET /catalog/search/suggestions` 返回 `entries[{kind,term}]`。综合、歌手、专辑、歌单分别对应 `all/artist/album/playlist`。两端均单独展示本机搜索历史，点击运营推荐词即可发起搜索 | 搜索推荐 |
| 搜索地区和数量 | `GET /catalog/search?term=…&kind=…&storefront=…&artwork=false` 返回 `entries`。含汉字的查询先用 `chineseMarket`，其余先用 `otherMarket`。音乐目录无结果时再试另一个不同地区。站内歌单只查一次。综合和分类分别应用 `searchGroupLimit`、`searchResultLimit` | 客户端配置 |
| 发现入口 | 首次进入展示 `defaultTab`。玩家手动切换优先。Web 可直接打开 `#/discover/playlists`、`#/discover/artists`、`#/discover/albums` | 客户端配置 |
| 发现歌单与分类 | `GET /catalog/playlists` 返回 `entries` 和有上架歌单的 `categories`。两端保留服务端排序，详情沿用原 selection ID | 歌单管理、分类与地区 |
| 精选题单曲目 | `POST /catalog/tracks` 接受 `source/storefront/kind/id`，返回 `entry`、`tracks`。可人工调整精选题单曲序，至少 4 首不同的可出题歌曲可上架。Apple 来源歌单的成员随上游刷新 | 歌单管理 → 编辑歌单 → 曲目与顺序 |
| 推荐歌手与地区热门 | `GET /catalog/artists/discover?storefront=…` 返回 `featured/popular/regions`。初始地区取 `artistRegion`。Flutter 的随机歌手从当前列表中选择 | 推荐歌手、分类与地区、客户端配置 |
| 推荐专辑 | `GET /catalog/albums/discover?collection=featured` 返回 `entries`，省略参数也读精选。独立 Web 还可切换 `collection=chart` 查看地区热门 | 推荐专辑 |
| 挑战与房间 | 专场详情使用 `defaultMode/clipSeconds`。手动调整或重玩传入的玩法、时长优先。`POST /games` 提交最终选择 | 客户端配置 |
| 排行榜 | `GET /leaderboard?classicVersion=3&scope=…&period=…` 使用 `boardScope/boardPeriod`。专场详情和经典结算使用该专场独立的全部时间榜，总榜以配置为初始值，可切换综合、歌手、专辑、歌单与时段，也可通过 `GET /leaderboard/entries` 查找具体专场 | 客户端配置 |
| 玩家和个人内容 | `/profile` 和 `/me/playlists` 通过游客身份读取。收藏、最近玩过、搜索历史及续局保留各设备状态。自动昵称词库作用于新昵称及重名建议 | 玩家管理、客户端配置 → 游客昵称词库 |
| 播放与计分 | 音源授权、音频缓存、房间容量、计时和入榜继续由服务端游戏协议及部署配置控制 | 游戏服务 |

两端启动和从后台回到前台时重新读取配置。Flutter 会刷新已打开的发现目录和搜索推荐词，Web 在切回可见标签页或重新打开目录时也会更新歌单、推荐词、歌手和专辑。已打开的对局沿用开局参数。

公共配置、发现目录、搜索和推荐词支持匿名读取。个人资料、个人歌单、开局与排行榜沿用现有用户凭证。

删除歌单将从发现列表、分类关联和两个推荐位移除，原 ID 的旧收藏将无法再开局。只想从发现页撤下时可选下架；历史对局保存的专场快照仍可查看。删除分类只解除关联。移出推荐歌手或专辑只调整推荐名单。

## 配置响应

`GET /catalog/client-config` 无需登录，使用示例反向代理时为 `GET /api/catalog/client-config`。数据格式如下，实际歌单 ID 和顺序以服务端响应为准。

```json
{
  "version": 1,
  "settings": {
    "homeBadge": "BEAT MATCH · 听歌抢答",
    "homeTitle": "听一段，猜歌名",
    "homeSubtitle": "选一个专场，独自挑战或和好友一起猜。",
    "homeArtwork": "",
    "searchHint": "搜歌手、专辑、歌单或歌名",
    "defaultTab": "playlists",
    "artistRegion": "CN",
    "chineseMarket": "HK",
    "otherMarket": "US",
    "defaultMode": "classic",
    "clipSeconds": 3,
    "boardScope": "global",
    "boardPeriod": "all",
    "searchGroupLimit": 5,
    "searchResultLimit": 40
  },
  "placements": {
    "home": ["quiz-mp3"],
    "search": ["quiz-mp3", "quiz-duets"]
  }
}
```

- 并行读取配置和 `GET /catalog/playlists`，按 ID 索引目录，再按 `placements.home`、`placements.search` 的数组顺序展示。响应仅包含上架 ID。空数组表示运营主动清空该推荐位。
- `defaultTab` 为 `playlists | artists | albums`，`defaultMode` 为 `classic | snippet`，`clipSeconds` 为 1–10。榜单范围为 `global | artist | album`，周期为 `all | week | day`。两个搜索展示数量均为 1–40；商店是两位大写代码。
- 未连接、旧服务没有该接口，或遇到未知版本时，首次加载时使用内置默认值。网络暂时失败时保留本次运行中已取得的配置。显式深链、用户已选择的地区、玩法或榜单优先于初始默认值。
- 现有歌单、精选歌手、精选专辑、搜索推荐词接口继续返回原结构。精选目录支持从本地目录或 Apple 搜索添加候选；新推荐须经服务端核验可出题歌曲数，歌手至少 10 首、专辑至少 4 首。访问 Apple 失败时界面会提示重试，当前推荐名单保留。

对应的 Flutter 页面在 `mobile/lib/screens/{home,catalog,discovery,playlists,artist_discovery,album_discovery,leaderboard}.dart`，Web 页面在 `web/src/{Home,Search,Explore,Detail,Board}.vue`。配置模型分别位于 `mobile/lib/data/client_content.dart` 和 `web/src/client-content.ts`。
