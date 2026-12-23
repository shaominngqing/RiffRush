# RiffRush 网页客户端

Vue 3、TypeScript 和 Vite 实现的独立游戏页面，与 Flutter 共用曲库、游客身份接口、房间协议和计分服务。浏览器保存自己的游客身份、最近专场和收藏。

## 本地体验

使用 Node.js 24，从仓库根目录执行以下命令。如果已有游戏 API 在运行，可以直接使用它。

```sh
npm --prefix server ci
npm --prefix web ci
RIFF_API_TARGET=http://127.0.0.1:18468 npm --prefix web run dev
```

打开 [网页版](http://127.0.0.1:5186/)。上例连接项目的本地歌单体验服务，启动 API 的命令见[本地体验版](../docs/design/PLAYLISTS.md#运行本地体验版)。省略 `RIFF_API_TARGET` 时会连接 8080 端口。`/api` 和 `/api/live` 通过同源代理访问游戏服务，游客登录会根据服务运行模式选择对应接口。

## 页面设计

- **手机**沿用 Flutter 的首页主视觉、玩家卡、创建与加入房间按钮和底部导航。答题时唱盘和题目信息并排，四个答案纵向排列，反馈时保持点击区域的位置和尺寸。
- **平板和桌面**在 700 CSS 像素以上切换为顶部导航。首页并排展示精选歌单与好友对战入口，专场详情并排展示玩法与曲目，答题页并排展示听歌舞台与答案。触屏用点按，鼠标悬停显示封面播放标记，键盘用 `/` 搜索、`1` 至 `4` 作答。
- **声音与动效**直接使用移动端的封面、字标、字体、图标和四个 WAV。Web Audio 解码真实采样，按与 Flutter 相同的每秒 20 个峰值分析片段，房间通过服务端协商共同起点。唱盘跟随播放进度，答题入场和进度条采用移动端弹簧参数，系统开启减少动态效果时关闭位移、旋转和彩纸。

## 构建

```sh
npm --prefix web run build
npm --prefix web run preview
```

构建包含 TypeScript 检查。将 `web/dist/` 发布到站点根目录，默认游戏请求走同源 `/api/`，实时连接走 `/api/live`。反向代理需支持 WebSocket 升级。独立 API 域名可在构建时用 `VITE_API_BASE` 指定，服务端须允许网页来源。[自托管部署说明](../docs/DEPLOYMENT.md)

`public/assets` 指向仓库已有的 `mobile/assets`，构建时会将实际文件复制到产物中。浏览器运行时直接加载这些静态文件，不依赖 Flutter 构建。
