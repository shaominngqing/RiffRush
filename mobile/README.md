# RiffRush 手机端发布

Android 和 iOS 发行包通过 `API_BASE_URL` 指定游戏服务，房间实时连接由同一地址派生。首次构建时，在 `mobile/` 目录复制 `config/self-hosted.example.json` 为 `config/release.json`，把示例地址换成自己实例的完整 HTTPS API 基址（含 `/api`，末尾不加斜杠）。这个本地文件已被 Git 忽略。

本地联调用 `--dart-define-from-file=config/local.example.json`。Flutter Web 默认使用同源 `/api`。

## Android

在 `mobile/android/key.properties` 中填写 RiffRush 发布密钥的信息。CI 可以通过 `RIFFRUSH_ANDROID_SIGNING_PROPERTIES` 指定这个文件的绝对路径。密钥和密码文件保存在版本库以外。

```properties
storeFile=/absolute/path/to/riffrush-release.jks
storePassword=<密钥库密码>
keyAlias=<签名别名>
keyPassword=<私钥密码>
```

在 `mobile` 目录运行 `flutter build apk --release --dart-define-from-file=config/release.json` 生成可分发的 APK。Google Play 使用 `flutter build appbundle --release --dart-define-from-file=config/release.json`。同包名覆盖升级要求签名一致，之前使用调试签名安装的内测版无法直接升级到正式签名包。卸载内测版会删除本地游客凭证、收藏和历史记录。

## iOS

在未纳入 Git 的 `ios/Flutter/Signing.local.xcconfig` 中设置 `DEVELOPMENT_TEAM = <你的团队 ID>`。按自己的发行身份配置 Runner 的 Bundle ID、证书和描述文件，然后在 `mobile` 目录运行 `flutter build ipa --release --dart-define-from-file=config/release.json`。只验证 release 编译时使用 `flutter build ios --release --no-codesign --dart-define-from-file=config/release.json`。

升级音频或缓存插件时，在测试 iPhone 上用 Release 模式跑一次音频回归。变更原生依赖后先清理构建产物，确保安装包使用本次解析的框架。以下命令使用本地配置指定的测试实例。测试会在该设备安装测试入口，完成后再安装游戏 IPA。

```sh
flutter clean
flutter pub get
flutter run --release -d <iPhone设备ID> --dart-define-from-file=config/release.json -t integration_test/audio_pipeline_test.dart
```

设备日志显示 `All tests passed!` 表示答题音效、断开测试音源后的十首缓存切换、详情页试听和真实 iTunes AAC 下载播放均已通过。

把测试入口换成 `integration_test/audio_recovery_test.dart` 可验证缓存目录恢复、下载重试、回到前台和自动换歌。试听连续两次下载失败时，新版对局由服务器从同一专场换歌；已经准备好的前几首继续使用。测试通过设备内的 HTTP 服务和随包 AAC 重现失败，最后一项通过 iTunes 在线连续播放十首。

`integration_test/instant_score_test.dart` 在答题音效读取缓存时模拟同类错误，验证本题得分和答题反馈仍会显示。正式游戏在手机上还应开声音核对首题试听、切题和答题音效。
