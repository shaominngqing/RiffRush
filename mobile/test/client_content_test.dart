import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/client_content.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/catalog.dart';
import 'package:riffrush/screens/home.dart';
import 'package:riffrush/screens/leaderboard.dart';
import 'package:riffrush/widgets/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ContentApi extends BackendClient {
  _ContentApi(super.prefs);
  final settings = <String, dynamic>{
    'homeTitle': '周末专场',
    'homeBadge': '本周推荐',
    'homeSubtitle': '来听听看',
    'homeArtwork': '',
    'searchHint': '找一张专辑',
    'defaultTab': 'artists',
    'artistRegion': 'JP',
    'chineseMarket': 'TW',
    'otherMarket': 'GB',
    'defaultMode': 'snippet',
    'clipSeconds': 7,
    'boardPeriod': 'week',
    'boardScope': 'album',
    'searchGroupLimit': 1,
    'searchResultLimit': 2,
  };
  final slots = {
    'home': ['b', 'removed', 'a'],
    'search': ['a'],
  };
  final requests = <Uri>[];
  final boardRequests = <(String, String)>[];
  final songs = [
    for (final id in ['a', 'b', 'c'])
      CatalogEntry(id: id, kind: 'playlist', title: '歌单 $id').toJson(),
  ];

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse(path);
    requests.add(uri);
    switch (uri.path) {
      case '/catalog/client-config':
        return {'version': 1, 'settings': settings, 'placements': slots};
      case '/catalog/playlists':
        return {'entries': songs, 'categories': []};
      case '/catalog/search/suggestions':
        return {
          'entries': [
            {'kind': 'all', 'term': '运营推荐词'},
          ],
        };
      case '/catalog/search':
        return {
          'entries': uri.queryParameters['storefront'] == 'TW' ? [] : songs,
        };
      case '/catalog/artists/discover':
        return {
          'featured': [],
          'popular': [],
          'regions': [
            {'code': 'JP', 'name': '日本'},
          ],
        };
      case '/catalog/tracks':
        return {'entry': songs.first, 'tracks': []};
      default:
        throw StateError(path);
    }
  }

  @override
  Future<Leaderboard> board(
    String period,
    String scope, {
    int classicVersion = 3,
    GameMode mode = GameMode.classic,
    int clipSeconds = 3,
    int offset = 0,
    int limit = 50,
  }) async {
    boardRequests.add((period, scope));
    return Leaderboard.fromJson({'entries': []});
  }
}

class _ContentState extends AppState {
  _ContentState(super.prefs) : api = _ContentApi(prefs);
  final _ContentApi api;
  @override
  _ContentApi get backend => api;
  @override
  Future<void> loadProfile() async {}
}

void main() {
  late _ContentState state;
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'search_history_all': ['我的搜索'],
    });
    state = _ContentState(await SharedPreferences.getInstance());
  });
  tearDown(() => state.dispose());
  test(
    'resolves published entries in slot order and respects empty and unsupported configurations',
    () async {
      await state.refreshContent();
      expect(state.placement(state.content.home).map((e) => e.id), ['b', 'a']);
      expect(state.placement(state.content.search).single.id, 'a');
      state.backend.slots['home'] = [];
      await state.refreshContent();
      expect(state.placement(state.content.home), isEmpty);
      expect(
        ClientContent.fromJson({'version': 2}).defaultMode,
        GameMode.classic,
      );
    },
  );

  testWidgets('home, search and discovery use the published content', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 980);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: HomeScreen(state: state),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('周末专场'), findsOneWidget);
    expect(find.text('本周推荐'), findsOneWidget);
    expect(
      tester.getCenter(find.text('歌单 b')).dx,
      lessThan(tester.getCenter(find.text('歌单 a')).dx),
    );
    await tester.tap(find.text('找一张专辑'));
    await tester.pumpAndSettle();
    expect(find.text('我的搜索'), findsOneWidget);
    expect(find.text('运营推荐词'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '歌单 a'), findsOneWidget);
    expect(find.widgetWithText(ListTile, '歌单 b'), findsNothing);
    await tester.tap(find.text('运营推荐词'));
    await tester.pumpAndSettle();
    final searches = state.backend.requests.where(
      (uri) => uri.queryParameters['kind'] == 'album',
    );
    expect(searches.map((u) => u.queryParameters['storefront']), ['TW', 'GB']);
    expect(
      find.byType(ListTile),
      findsNWidgets(3),
    ); // Three non-playlist groups, one row each.
    await tester.tap(find.widgetWithText(ChoiceChip, '专辑'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('发现'));
    await tester.pumpAndSettle();
    expect(
      state.backend.requests
          .where((u) => u.path == '/catalog/artists/discover')
          .single
          .queryParameters['storefront'],
      'JP',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'detail and ranking keep explicit and manual selections when settings change',
    (tester) async {
      await state.refreshContent();
      final entry = CatalogEntry.fromJson(state.backend.songs.first);
      Widget detail({GameMode? mode, int? seconds}) => MaterialApp(
        theme: riffTheme(),
        home: CatalogDetailScreen(
          key: ValueKey((mode, seconds)),
          state: state,
          entry: entry,
          initialDetail: CatalogDetail.fromJson({
            'entry': entry.toJson(),
            'tracks': [
              for (int i = 0; i < 4; i++)
                {
                  'id': '$i',
                  'title': '曲目 $i',
                  'artist': '测试',
                  'artwork': '',
                  'previewUrl': '',
                },
            ],
          }),
          initialMode: mode,
          initialSeconds: seconds,
        ),
      );
      await tester.pumpWidget(detail());
      await tester.pumpAndSettle();
      expect(find.text('每次听 7 秒'), findsOneWidget);
      await tester.tap(find.text('经典抢答'));
      state.backend.settings['clipSeconds'] = 9;
      await state.refreshContent();
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      await tester.pumpWidget(detail(mode: GameMode.snippet, seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('每次听 2 秒'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: LeaderboardScreen(state: state),
        ),
      );
      await tester.pumpAndSettle();
      expect(state.backend.boardRequests.last, ('week', 'album'));
      await tester.tap(find.text('歌手'));
      await tester.pumpAndSettle();
      state.backend.settings['boardScope'] = 'global';
      state.backend.settings['boardPeriod'] = 'day';
      await state.refreshContent();
      await tester.pumpAndSettle();
      expect(state.backend.boardRequests.last, ('day', 'artist'));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
