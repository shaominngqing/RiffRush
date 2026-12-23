import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/album_discovery.dart';
import 'package:riffrush/screens/catalog.dart';
import 'package:riffrush/widgets/theme.dart';

class _Albums extends Fake implements BackendClient {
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

  final searches = <String>[];
  int loads = 0;
  Json album(int id, String name) => CatalogEntry(
    id: id.toString(),
    title: name,
    kind: 'album',
    subtitle: '测试艺人 $id',
    storefront: 'CN',
  ).toJson();

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse(path);
    switch (uri.path) {
      case '/catalog/albums/discover':
        loads++;
        return {
          'entries': [for (var i = 0; i < 12; i++) album(i, '热门专辑 $i')],
          'sourceLabel': 'Apple Music 中国大陆热门专辑',
        };
      case '/catalog/search':
        expect(uri.queryParameters['kind'], 'album');
        searches.add(
          '${uri.queryParameters['storefront']}:${uri.queryParameters['term']}',
        );
        if (uri.queryParameters['storefront'] == 'HK') return {'entries': []};
        return {
          'entries': [album(100, '跨地区发行的一张专辑')],
        };
      case '/catalog/tracks':
        return {'entry': body!, 'tracks': []};
      default:
        throw StateError(path);
    }
  }
}

class _State extends AppState {
  _State(super.prefs, this.api);
  final _Albums api;
  @override
  _Albums get backend => api;
}

void main() {
  testWidgets('专辑可浏览、搜索、进入详情并返回原目录', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = _Albums();
    final state = _State(await SharedPreferences.getInstance(), api);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: Scaffold(body: AlbumDiscoveryScreen(state: state)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('热门专辑 0'), findsOneWidget);
    await tester.tap(find.text('热门专辑 0'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CatalogDetailScreen>(find.byType(CatalogDetailScreen))
          .entry
          .id,
      '0',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '范特西');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(api.searches, ['HK:范特西', 'US:范特西']);
    expect(find.text('跨地区发行的一张专辑'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(api.loads, 1);
    expect(find.text('热门专辑 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in [
    const Size(320, 550),
    const Size(390, 680),
    const Size(768, 240),
    const Size(1280, 540),
  ]) {
    testWidgets('专辑网格大字号可滚动 ${size.width}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = _State(await SharedPreferences.getInstance(), _Albums());
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.6),
            ),
            child: Scaffold(body: AlbumDiscoveryScreen(state: state)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('热门专辑 11'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('热门专辑 11').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
