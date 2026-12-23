import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/leaderboard.dart';
import 'package:riffrush/widgets/result_leaderboard.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/widgets/theme.dart';

class _Charts extends Fake implements BackendClient {
  @override
  String uid = 'mine';
  final calls = <String>[];
  String? portraitRequest;
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    if (path == '/catalog/tracks') {
      return {
        'entry': {
          ...?body,
          'title': '专场',
          'subtitle': '音乐',
          'artwork': 'https://example.test/cover.jpg',
        },
        'tracks': [],
      };
    }
    portraitRequest = path;
    return {'artwork': 'https://example.test/artist.jpg'};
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
    calls.add('$period/$scope');
    final entries = [
      for (final (i, name) in ['晚风贝斯手', '橘子电台', '青柠鼓手', '春雨主唱'].indexed)
        {
          'nickname': name,
          'uid': 'p$i',
          'avatar': [2, 0, 3, 1][i],
          'rank': i + 1,
          'correct': 10 - i,
          'questions': 10,
          'elapsed': 43210 + i * 3700,
          'score': 9876.5 - i * 823.2,
          'finishedAt': 1795583100000,
          'gameCreatedAt': 1795582950000,
          'joinedAt': 1795480000000,
          'setTitle': '陈奕迅',
          'rounds': [
            for (var j = 0; j < 10; j++)
              {
                'title': '歌曲 ${j + 1}',
                'outcome': j < 10 - i ? 'hit' : 'timeout',
                'elapsed': j < 10 - i ? 1000 + j * 250 : 10000,
              },
          ],
        },
    ];
    return Leaderboard.fromJson({
      'entries': scope == 'global' ? entries : [],
      if (scope == 'global')
        'popularArtists': [
          const CatalogEntry(id: '12345', title: '林俊杰').toJson(),
        ],
      'mine': scope == 'global'
          ? {
              ...entries.last,
              'rank': 54,
              'uid': 'mine',
              'nickname': '薄荷电台',
              'avatar': 4,
              'score': 5032.1,
            }
          : null,
    });
  }
}

class _PagedChart extends _Charts {
  final pages = <(String, int)>[];
  @override
  Future<Leaderboard> board(
    String period,
    String scope, {
    int classicVersion = 3,
    GameMode mode = GameMode.classic,
    int clipSeconds = 3,
    int limit = 50,
    int offset = 0,
  }) async {
    pages.add((scope, offset));
    Json row(int rank) => {
      'uid': rank == 57 ? 'mine' : 'player$rank',
      'nickname': rank == 57 ? '我的昵称' : '听友$rank',
      'avatar': 1,
      'rank': rank,
      'score': 10000 - rank,
      'correct': 10,
    };
    return Leaderboard.fromJson({
      'total': 60,
      'mine': row(57),
      'entries': [
        for (
          var rank = offset + 1;
          rank <= offset + limit && rank <= 60;
          rank++
        )
          row(rank),
      ],
    });
  }
}

class _Filters extends _Charts {
  final slowArtist = Completer<Leaderboard>();
  final searches = <(String, String)>[];
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    final uri = Uri.parse(path);
    if (uri.path != '/leaderboard/entries') {
      return super.request(method, path, body: body, auth: auth);
    }
    final kind = uri.queryParameters['kind']!,
        term = uri.queryParameters['term']!;
    searches.add((kind, term));
    return {
      'entries': [
        if ((kind == 'global' || kind == 'artist') && '许嵩'.contains(term))
          const CatalogEntry(
            id: '601736777',
            title: '许嵩',
            storefront: 'TW',
          ).toJson(),
      ],
    };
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
    calls.add('$period/$scope');
    if (scope == 'artist') return slowArtist.future;
    final row = {
      'uid': 'mine',
      'avatar': 2,
      'nickname': '柚子主唱',
      'rank': 1,
      'score': period == 'week' ? 8120 : 8460,
      'correct': 10,
      'setTitle': '许嵩',
      'scope': 'itunes:TW:artist:601736777',
    };
    final empty = scope.contains(':artist:') && period == 'day';
    return Leaderboard.fromJson({
      'entries': empty ? [] : [row],
      'total': empty ? 0 : 1,
      'mine': empty ? null : row,
    });
  }
}

class _State extends AppState {
  _State(super.prefs, this.api);
  final _Charts api;
  @override
  _Charts get backend => api;
}

void main() {
  testWidgets(
    'global filters preserve time when selecting a set and discard a late response',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final api = _Filters(), prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: LeaderboardScreen(state: _State(prefs, api)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('歌手'));
      await tester.pump();
      await tester.tap(find.text('歌单'));
      await tester.pumpAndSettle();
      api.slowArtist.complete(Leaderboard.fromJson({'entries': []}));
      await tester.pumpAndSettle();
      expect(find.text('歌单汇总榜'), findsOneWidget);
      expect(find.text('这个范围还没有成绩'), findsNothing);
      await tester.tap(find.text('综合'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('本周'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('找专场'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '没有这个名字');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的专场，试试其他名称。'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '许嵩');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pumpAndSettle();
      expect(api.searches.last, ('global', '许嵩'));
      await tester.tap(find.widgetWithText(ListTile, '许嵩'));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'week/itunes:TW:artist:601736777');
      expect(find.text('许嵩挑战榜'), findsOneWidget);
      await tester.tap(find.text('今日'));
      await tester.pumpAndSettle();
      expect(find.text('暂未上榜'), findsOneWidget);
      await tester.tap(find.text('查看全部时间'));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'all/itunes:TW:artist:601736777');
      await tester.tap(find.byTooltip('清除专场筛选'));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'all/artist');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('global leaderboard locates my record beyond two pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final api = _PagedChart();
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: LeaderboardScreen(
          state: _State(await SharedPreferences.getInstance(), api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('定位到我'));
    await tester.pumpAndSettle();
    expect(api.pages, [('global', 0), ('global', 48)]);
    final own = find.byWidgetPredicate(
      (w) => w is EntryRankRow && w.mine && w.entry.rank == 57,
    );
    expect(own.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('scoped leaderboard locates my record past the first page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final api = _PagedChart();
    const entry = CatalogEntry(id: '123', kind: 'album', title: '自定义');
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: LeaderboardScreen(
          state: _State(await SharedPreferences.getInstance(), api),
          entry: entry,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(api.pages, [(entry.key, 0)]);
    await tester.tap(find.text('定位到我'));
    await tester.pumpAndSettle();
    expect(api.pages, [(entry.key, 0), (entry.key, 50)]);
    final own = find.byWidgetPredicate(
      (w) => w is EntryRankRow && w.mine && w.entry.rank == 57,
    );
    expect(own.hitTestable(), findsOneWidget);
    await tester.tap(own);
    await tester.pumpAndSettle();
    expect(find.textContaining('第 57 名'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  test(
    'run comparison covers first entry, a lower score, new best and ties',
    () {
      RunStanding standing(double? previous, bool best) =>
          RunStanding.fromJson({
            'previousScore': previous,
            'previousRank': previous == null ? null : 8,
            'rank': 5,
            'personalBest': best,
            'opponents': 7,
            'beaten': 3,
          });
      expect(standing(null, true).comparison('许嵩', 7508), '首次登上许嵩挑战榜，第 5 名');
      expect(standing(8120, false).comparison('许嵩', 7508), '距我的专场最佳还差 612.0 分');
      expect(
        standing(8120, true).comparison('许嵩', 8460),
        '刷新专场个人最佳，提升 340.0 分',
      );
      expect(standing(8120, true).comparison('许嵩', 8120), '追平个人最佳，用时更短');
      expect(standing(8120, false).comparison('许嵩', 8120), '追平专场个人最佳');
      expect(standing(8120, true).peers, '本专场已有 8 人上榜');
    },
  );
  testWidgets(
    'result board can retry a failed fetch and display an empty board',
    (tester) async {
      final request = Completer<Leaderboard>();
      var retries = 0;
      Widget result(Future<Leaderboard> board) => MaterialApp(
        home: Scaffold(
          body: ResultLeaderboard(
            title: '自定义',
            board: board,
            onOpen: () {},
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pumpWidget(result(request.future));
      expect(find.text('正在加载榜单'), findsOneWidget);
      request.completeError(StateError('offline'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('排名暂未取到'));
      expect(retries, 1);
      await tester.pumpWidget(
        result(Future.value(Leaderboard.fromJson({'entries': []}))),
      );
      await tester.pumpAndSettle();
      expect(find.text('榜首虚位以待'), findsOneWidget);
      expect(find.text('首次上榜'), findsNothing);
    },
  );
  testWidgets(
    'all four chart scopes switch in place and retain personal run details',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'nickname': '薄荷电台', 'avatar': 4});
      final api = _Charts();
      final state = _State(await SharedPreferences.getInstance(), api);
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: Scaffold(body: LeaderboardScreen(state: state, embedded: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(api.calls, ['all/global']);
      await tester.tap(find.text('晚风贝斯手'));
      await tester.pumpAndSettle();
      expect(find.text('总用时 43.210 秒'), findsOneWidget);
      expect(find.text('最快答对'), findsOneWidget);
      expect(find.text('10 首'), findsOneWidget);
      expect(find.text('玩家加入'), findsOneWidget);
      expect(find.text('逐题答题用时'), findsOneWidget);
      Navigator.of(tester.element(find.text('总用时 43.210 秒'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的排名'));
      await tester.pumpAndSettle();
      expect(find.textContaining('第 54 名'), findsWidgets);
      Navigator.of(tester.element(find.text('薄荷电台 · 你'))).pop();
      await tester.pumpAndSettle();
      for (final choice in {
        '歌手': 'artist',
        '专辑': 'album',
        '歌单': 'playlist',
        '综合': 'global',
      }.entries) {
        await tester.tap(find.text(choice.key));
        await tester.pumpAndSettle();
        expect(api.calls.last, 'all/${choice.value}');
        expect(find.byType(TextField), findsNothing);
        expect(find.text('片段猜歌'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
