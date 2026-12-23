# 自托管 RiffRush

下面以 Linux、Docker 和宿主机上的 Nginx 为例。准备自己的站点域名、有效证书和一个可持久保存的数据目录。示例中的 `game.example.org` 需要替换成你的域名。

## 准备实例配置

新实例首次配置时，在仓库根目录执行以下命令，随后编辑 `.private/server.env`。将 `ALLOWED_ORIGINS` 设为实际网页来源，例如 `https://game.example.org`。多个来源用逗号分隔。

```sh
install -d -m 700 .private
install -m 600 server/.env.example .private/server.env
```

自托管服务使用 `APP_MODE=self-hosted`。升级旧实例时，保留原有私有环境文件、`SQLITE_PATH` 和数据挂载，仅将运行模式更新为这个名称。首次部署使用示例中的 `/data/players.sqlite`。

`PLAYLIST_PERSONAL_PLAYBACK` 控制歌单能否使用匹配到的试听片段，默认关闭，按本实例的音源授权设置。Apple Music 编辑歌单需要读取上游实时列表时，可在服务端提供 `APPLE_MUSIC_DEVELOPER_TOKEN`。站点联系邮箱和备案展示字段均可留空。

## 构建与启动

以下命令从仓库根目录执行。网页使用 Node.js 24 构建。容器以 UID 1000 写数据，示例将 API 端口仅发布到宿主机回环地址。

```sh
npm --prefix web ci
npm --prefix web run build
docker build -t riffrush-api:local ./server
sudo install -d -o 1000 -g 1000 /var/lib/riffrush
docker run -d --name riffrush-api --restart unless-stopped \
  --env-file .private/server.env -e HOST=0.0.0.0 \
  -p 127.0.0.1:8080:8080 -v /var/lib/riffrush:/data riffrush-api:local
curl -fsS http://127.0.0.1:8080/health
```

预期健康响应包含 `"ok":true` 和 `"mode":"self-hosted"`。也可直接用 Node.js 24 运行 `npm --prefix server ci`、`npm --prefix server run build` 和 `node --env-file=.private/server.env server/dist/index.js`。此时将 `SQLITE_PATH` 改为运行账户可写的本地路径，服务默认监听回环地址。

## 网页、API 与 HTTPS

将域名指向 HTTPS 入口并配置该域名的证书。模板默认从 `/etc/letsencrypt/live/<域名>/` 读取证书和私钥。使用其他证书路径时调整生成的配置。以下示例适用于从 `conf.d` 加载虚拟主机的 Nginx，`envsubst` 来自 gettext。

```sh
export RIFFRUSH_DOMAIN=game.example.org
export RIFFRUSH_LISTEN_ADDRESS=0.0.0.0
sudo install -d /var/www/riffrush
sudo cp -R web/dist/. /var/www/riffrush/
sudo install -m 644 deploy/domain/routes.conf /etc/nginx/riffrush-routes.conf
envsubst '${RIFFRUSH_LISTEN_ADDRESS} ${RIFFRUSH_DOMAIN}' \
  < deploy/domain/nginx.conf.template > .private/riffrush.conf
sudo install -m 644 .private/riffrush.conf /etc/nginx/conf.d/riffrush.conf
sudo nginx -t && sudo nginx -s reload
```

首页从 `/` 提供静态资源，`/admin/` 跳转到管理页，`/api/` 去掉前缀后转到游戏服务，`/api/live` 支持 WebSocket Upgrade。证书签发及续期由实际使用的 HTTPS 入口管理。

## 验收与升级

1. 打开首页，检查 `https://<你的域名>/api/health`。在服务启动日志中取得首次设置路径，保留 URL 片段，在自己的后台完成设密。
2. 按[手机端发布说明](../mobile/README.md)指定同一实例的 API。用网页和手机加入同一房间，验证双方看到同一题、都能播放和提交答案，完赛后可以查询成绩。
3. 更新服务前，使用 SQLite 在线备份命令保存一致的快照，例如 `sqlite3 /var/lib/riffrush/players.sqlite ".backup '/安全目录/players.sqlite'"`，再对备份运行 `PRAGMA quick_check;`。备份目录应在实例私有存储中。
4. 用版本标记保存旧镜像和网页产物。停止旧进程，再以原挂载及私有配置启动新版本。核对玩家、房间恢复和榜单后切换网页。涉及数据库迁移时，先在备份副本上验证回滚路径。
