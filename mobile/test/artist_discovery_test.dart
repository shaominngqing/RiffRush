import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/artist_discovery.dart';
import 'package:riffrush/screens/catalog.dart';
import 'package:riffrush/widgets/theme.dart';

class _ArtistBackend extends Fake implements BackendClient {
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

  @override
  Future<String?> artistPortrait(CatalogEntry entry) async => entry.artwork;

  final regions = <String>[];
  final searches = <String>[];
  Json artist(String id, String name) =>
      CatalogEntry(id: id, title: name).toJson();

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse(path);
    switch (uri.path) {
      case '/catalog/artists/discover':
        final region = uri.queryParameters['storefront']!;
        regions.add(region);
        return {
          'regions': [
            {'code': 'CN', 'name': '中国大陆'},
            {'code': 'HK', 'name': '中国香港'},
          ],
          'featured': [
            artist('1', '精选歌手甲'),
            for (var i = 4; i < 12; i++) artist('$i', '艺人 $i'),
          ],
          'popular': [artist('2', '$region 热门歌手')],
          'sourceLabel': 'Apple Music 热门歌曲',
        };
      case '/catalog/search':
        searches.add(uri.queryParameters['term']!);
        return {
          'entries': [artist('3', '搜索歌手乙')],
        };
      case '/catalog/tracks':
        return {'entry': body!, 'tracks': []};
      default:
        throw StateError(path);
    }
  }
}

class _ArtistState extends AppState {
  _ArtistState(super.prefs, this.api);
  final _ArtistBackend api;
  @override
  _ArtistBackend get backend => api;
}

void main() {
  testWidgets('艺人收藏、地区切换、随机与输入法搜索', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = _ArtistBackend();
    final state = _ArtistState(await SharedPreferences.getInstance(), api);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: Scaffold(body: ArtistDiscoveryScreen(state: state)),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.regions, ['CN']);
    await tester.tap(find.byTooltip('收藏 精选歌手甲'));
    await tester.pumpAndSettle();
    expect(state.entries('favorites').single.title, '精选歌手甲');
    await tester.tap(find.text('地区热门'));
    await tester.pumpAndSettle();
    expect(find.text('CN 热门歌手'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中国香港').last);
    await tester.pumpAndSettle();
    expect(api.regions, ['CN', 'HK']);
    await tester.tap(find.text('随机选一位'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CatalogDetailScreen>(find.byType(CatalogDetailScreen))
          .entry
          .title,
      'HK 热门歌手',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    final controller = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    controller.value = const TextEditingValue(
      text: '陈',
      composing: TextRange(start: 0, end: 1),
    );
    await tester.pump(const Duration(milliseconds: 380));
    expect(api.searches, isEmpty);
    controller.clearComposing();
    await tester.pump(const Duration(milliseconds: 380));
    await tester.pumpAndSettle();
    expect(api.searches, ['陈']);
    expect(find.text('搜索歌手乙'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('HK 热门歌手'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('歌手浏览按可用宽度分栏，低高度可滚动', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = _ArtistState(
      await SharedPreferences.getInstance(),
      _ArtistBackend(),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [
      const Size(320, 550),
      const Size(390, 680),
      const Size(768, 240),
      const Size(1280, 540),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(size),
          theme: riffTheme(),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.6),
            ),
            child: Scaffold(body: ArtistDiscoveryScreen(state: state)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.widgetWithText(ListTile, '精选歌手甲'));
      final second = tester.getTopLeft(find.widgetWithText(ListTile, '艺人 4'));
      if (size.width < 700) {
        expect(first.dx, second.dx);
      } else {
        expect(first.dy, second.dy);
        expect(first.dx, lessThan(second.dx));
      }
      await tester.scrollUntilVisible(
        find.text('艺人 11'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.text('艺人 11').hitTestable(),
        findsOneWidget,
        reason: size.toString(),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
