import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/playlists.dart';
import 'package:riffrush/widgets/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Songs extends Fake implements BackendClient {
  @override
  Future<Leaderboard> board(
    String period,
    String scope, {
    int classicVersion = 3,
    GameMode mode = GameMode.classic,
    int clipSeconds = 3,
    int limit = 50,
    int offset = 0,
  }) async => Leaderboard.fromJson({'entries': []});

  String? imported;
  Json get entry => {
    'source': 'netease',
    'kind': 'playlist',
    'storefront': 'CN',
    'id': '2860516012',
    'title': '李荣浩',
    'subtitle': 'Why-you-so-beautiful',
    'trackCount': 50,
    'recognizedCount': 2,
    'playableCount': 1,
  };

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse(path);
    switch (uri.path) {
      case '/catalog/playlists':
        return {
          'categories': ['华语', '欧美'],
          'entries': [
            {
              'source': 'theme',
              'kind': 'playlist',
              'storefront': 'CN',
              'id': 'mandopop',
              'title': '华语流行',
              'subtitle': '华语流行金曲',
              'trackCount': 32,
              'playableCount': 16,
              'artists': ['周杰伦', '林俊杰'],
              'tags': ['华语'],
            },
            {
              'source': 'theme',
              'kind': 'playlist',
              'storefront': 'CN',
              'id': 'rock',
              'title': '摇滚',
              'subtitle': '摇滚现场',
              'artists': ['Queen'],
              'tags': ['欧美'],
            },
          ],
        };
      case '/catalog/tracks':
        return {
          'entry': entry,
          'tracks': [],
          'listing': [
            {'title': '老街', 'artist': '李荣浩', 'catalogTrackId': '12'},
          ],
        };
      case '/me/playlists/import':
        imported = body!['text'] as String;
        return {
          'entry': entry,
          'tracks': [
            {
              'id': '12',
              'title': '老街',
              'artist': '李荣浩',
              'artwork': '',
              'previewUrl': 'https://example.org/12.m4a',
            },
          ],
          'listing': [
            {'title': '老街', 'artist': '李荣浩', 'catalogTrackId': '12'},
            {'title': '不可出题的曲目', 'artist': '李荣浩', 'catalogTrackId': '13'},
          ],
        };
      case '/me/playlists':
        return {
          'entries': [entry],
        };
      default:
        throw StateError(path);
    }
  }
}

class _State extends AppState {
  _State(super.prefs, this.api);
  final _Songs api;
  @override
  _Songs get backend => api;
}

void main() {
  testWidgets('主题可按艺人搜索并收藏，网易云导入留在我的歌单', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = _Songs();
    final state = _State(await SharedPreferences.getInstance(), api);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: Scaffold(body: PlaylistScreen(state: state)),
      ),
    );
    await tester.pumpAndSettle();
    int columns() =>
        (tester.widget<SliverGrid>(find.byType(SliverGrid).first).gridDelegate
                as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount;
    for (final (size, expectedColumns) in [
      (const Size(320, 650), 2),
      (const Size(390, 760), 2),
      (const Size(768, 320), 3),
      (const Size(1280, 900), 5),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(columns(), expectedColumns);
      if (size.height < size.width) {
        await tester.ensureVisible(find.byTooltip('收藏摇滚'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
    tester.view.physicalSize = const Size(320, 650);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(columns(), 1);
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(390, 760);
    await tester.pumpAndSettle();
    expect(find.text('我的歌单'), findsNothing);
    expect(find.text('导入歌单'), findsNothing);
    expect(find.text('华语流行'), findsOneWidget);
    expect(find.text('摇滚'), findsOneWidget);
    final thumb = tester.getRect(find.bySemanticsLabel('查看华语流行'));
    expect(tester.getTopLeft(find.text('华语流行')).dy, greaterThan(thumb.bottom));
    expect(
      tester.getTopLeft(find.byTooltip('收藏华语流行')).dy,
      greaterThan(thumb.bottom),
    );
    expect(find.byTooltip('开始猜华语流行'), findsNothing);
    await tester.tapAt(thumb.bottomRight - const Offset(22, 22));
    await tester.pumpAndSettle();
    expect(find.text('歌单详情'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('16 首'), findsOneWidget);
    expect(find.textContaining('32 首'), findsNothing);
    expect(find.text('歌单广场'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '欧美'));
    await tester.pumpAndSettle();
    expect(find.text('摇滚'), findsOneWidget);
    expect(find.text('华语流行'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '全部'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '周杰伦');
    await tester.pumpAndSettle();
    expect(find.text('摇滚'), findsNothing);
    await tester.tap(find.byTooltip('收藏华语流行'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('取消收藏华语流行'), findsOneWidget);
    Navigator.of(tester.element(find.byType(PlaylistScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => PageFrame(
          title: '我的歌单',
          child: PlaylistScreen(state: state, personal: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('我的歌单'), findsOneWidget);
    expect(find.text('搜索歌单或艺人'), findsNothing);
    expect(find.text('我收藏的'), findsOneWidget);
    expect(find.text('华语流行'), findsOneWidget);
    await tester.tap(find.text('导入歌单'));
    await tester.pumpAndSettle();
    const text =
        '分享歌单: 李荣浩 Why-you-so-beautiful https://music.163.com/m/playlist?id=2860516012';
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.text('导入到我的歌单'));
    await tester.pumpAndSettle();
    expect(api.imported, text);
    expect(find.textContaining('1 首可玩'), findsOneWidget);
    expect(find.textContaining('50 首'), findsNothing);
    expect(find.text('不可出题的曲目'), findsNothing);
    expect(find.text('开始猜'), findsNothing);
    expect(find.text('老街'), findsOneWidget);
    expect(find.text('发布到广场'), findsNothing);
    expect(find.text('歌曲列表'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('我导入的'), findsOneWidget);
    expect(find.text('李荣浩'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('查看李荣浩'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 首可玩'), findsOneWidget);
    expect(find.text('老街'), findsNothing);
    expect(find.text('歌曲列表'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
