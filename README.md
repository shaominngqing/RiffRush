<a href="https://riffrush.shaomingqing.cn/">
  <picture>
    <source media="(max-width: 600px)" srcset="docs/images/masthead-narrow.webp">
    <img src="docs/images/masthead-wide.webp" width="1120" alt="RiffRush · 听前奏，猜歌名。点击在线试玩">
  </picture>
</a>

<p align="center">挑一张熟悉的专辑，听几秒，猜猜是哪首歌。<br>也可以把房间码发给好友，看看谁先听出来。</p>

<p align="center"><a href="#本地运行">本地运行</a> · <a href="docs/DEPLOYMENT.md">自托管部署</a> · <a href="docs/PLAN.md">系统架构</a> · <a href="mobile/README.md">手机端发布</a></p>

<details>
<summary>预览网页版首页</summary>

![RiffRush 网页首页，左侧可选主题歌单，右侧可创建或加入好友房间](docs/images/web-home.webp)

</details>

## 玩一局

从首页搜索歌手、专辑或歌曲，或者去「发现」挑一张主题歌单。手上已有网易云音乐歌单的分享链接，也可以导入「我的歌单」，用匹配到的曲目开局。

| 玩法 | 一局怎么玩 |
| --- | --- |
| **经典抢答** | 每题限时 10 秒，从四个歌名中选一个。答得越快，时间分越高，连续答对还有加分。完赛后可查看专场排名。 |
| **片段猜歌** | 自选 1～10 秒的片段，答题不限时。没听清可以重播，没听出来可以跳过，结算时回看本局成绩。 |
| **好友对战** | 2～5 人用六位房间码加入同一局。所有人听同一片段，各自提交答案，揭晓后继续下一题。 |

![同一答题界面在歌手、歌单和专辑专场中的实际画面，展示倒计时、封面与四个歌名选项](docs/design/guess-song/three-entries.png)

[观看答题演示](docs/design/guess-song/cover-choices.mp4) · [查看计分规则](docs/design/SCORING-V3.md)

## 本地运行

### 网页版

准备 Node.js 24。在仓库根目录打开两个终端。第一个终端安装依赖并启动游戏服务，玩家和成绩会写入本地 SQLite 文件。

```sh
npm --prefix server ci
npm --prefix server run build
(cd server && APP_MODE=self-hosted SQLITE_PATH=.data/web.sqlite node dist/index.js)
```

第二个终端启动 Vue 客户端。

```sh
npm --prefix web ci
npm --prefix web run dev
```

打开 [本地网页版](http://127.0.0.1:5186/)。页面会把同源的 `/api` 请求转发到本机 8080 端口。可以先搜索歌手或专辑开一局。主题歌单可玩的曲目取决于实例配置的音源，具体设置见[部署说明](docs/DEPLOYMENT.md#准备实例配置)。

### Android 与 iOS 模拟器

移动端使用 Flutter 3.41.4。先停止占用 8080 端口的游戏服务，下面的脚本会自行启动本地 API。Android 真机通过 USB 调试时，先执行 `adb reverse tcp:8080 tcp:8080`。

```sh
npm --prefix server ci
(cd mobile && flutter pub get)
flutter devices
./scripts/run-local.sh -d DEVICE_ID
```

将 `DEVICE_ID` 换成上一步列出的设备 ID。省略 `-d DEVICE_ID` 可在 Chrome 中运行 Flutter 版。给手机分发安装包时，在构建配置中填写该设备可访问的 HTTPS API 地址。[手机端构建与签名](mobile/README.md)

## 自托管与运营

一个 RiffRush 实例由一个 Node.js 游戏进程和一份 SQLite 数据库支撑。Flutter 与 Vue 共用游客身份接口、曲库和房间协议。服务端出题、计时、判分并保存成绩，客户端直接从音源下载和播放片段。每个实例都有自己的玩家、房间和排行榜。[系统架构](docs/PLAN.md)

部署网页时，将 Vue 构建产物作为静态站点发布，反向代理把 `/api/` 和 WebSocket 入口 `/api/live` 转给游戏进程。域名、证书和持久化目录由部署者配置。[自托管部署与验收](docs/DEPLOYMENT.md)

本地运行后，打开[管理后台](http://127.0.0.1:8080/admin/)。首次设密需要使用服务日志中带 `#setup=…` 的一次性路径。管理员可以调整首页精选歌单、搜索推荐和玩家资料，两端从同一个 API 读取配置。[客户端内容配置](docs/design/CLIENT-CONTENT.md)

## 开发入口

| 目录 | 内容 |
| --- | --- |
| [mobile/](mobile/) | Flutter 客户端、原生工程、播放与音频缓存 |
| [web/](web/) | Vue 3 网页客户端，适配桌面和手机浏览器 |
| [server/](server/) | TypeScript 游戏服务、HTTP 与 WebSocket 接口、SQLite 迁移和管理后台 |
| [scripts/](scripts/) 与 [deploy/](deploy/) | 本地启动、资源维护脚本和 Nginx 配置模板 |

安装对应端的依赖后，从仓库根目录运行检查。

```sh
npm --prefix server run check
npm --prefix server test
npm --prefix web run build
(cd mobile && flutter analyze && flutter test)
```

[曲库维护与歌单导入](docs/design/PLAYLISTS.md) · [音频恢复与验证](docs/AUDIO-RECOVERY-2026-11-25.md)
