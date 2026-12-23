import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/music/catalog.dart';
import 'package:riffrush/screens/catalog.dart';
import 'package:riffrush/screens/home.dart';
import 'package:riffrush/widgets/theme.dart';

class AlbumCatalog extends Fake implements MusicCatalog {
  final int count;
  AlbumCatalog(this.count);
  @override
  Future<CatalogDetail> detail(CatalogEntry entry) async =>
      CatalogDetail.fromJson({
        'entry': entry.toJson(),
        'artist': {...entry.toJson(), 'kind': 'artist', 'title': '测试歌手'},
        'tracks': List.generate(
          count,
          (i) => {
            'id': '$i',
            'title': '歌曲 $i',
            'artist': '测试歌手',
            'artwork': '',
            'previewUrl': '',
          },
        ),
      });
}

class CatalogState extends AppState {
  final MusicCatalog source;
  @override
  MusicCatalog get catalog => source;
  CatalogState(super.prefs, this.source);
}

class SearchCatalog extends AlbumCatalog {
  final covers = <String, Completer<List<CatalogEntry>>>{};
  SearchCatalog() : super(10);
  @override
  Future<List<CatalogEntry>> search(
    String term,
    String kind,
    String storefront, {
    bool includeArtwork = true,
  }) async {
    if (kind != 'artist') return [];
    if (includeArtwork) {
      return (covers[term] = Completer<List<CatalogEntry>>()).future;
    }
    return [CatalogEntry(id: term, title: term)];
  }
}

void main() {
  testWidgets(
    'results are clickable while covers are pending; cover failure is optional',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final catalog = SearchCatalog();
      final state = CatalogState(
        await SharedPreferences.getInstance(),
        catalog,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: CatalogScreen(state: state),
        ),
      );
      await tester.enterText(find.byType(TextField), '陈奕迅');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(catalog.covers['陈奕迅']!.isCompleted, isFalse);
      expect(find.byType(RiffWait), findsNothing);
      expect(find.text('陈奕迅'), findsWidgets);
      await tester.tap(find.widgetWithText(ListTile, '陈奕迅'));
      await tester.pumpAndSettle();
      expect(find.byType(CatalogDetailScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      catalog.covers['陈奕迅']!.completeError(StateError('cover offline'));
      await tester.pumpAndSettle();
      expect(find.text('暂时没找到音乐'), findsNothing);
      expect(find.widgetWithText(ListTile, '陈奕迅'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );

  testWidgets('old artwork response cannot replace a newer search', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final catalog = SearchCatalog();
    final state = CatalogState(await SharedPreferences.getInstance(), catalog);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: CatalogScreen(state: state),
      ),
    );
    for (final term in ['陈奕迅', '五月天']) {
      await tester.enterText(find.byType(TextField), term);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
    }
    catalog.covers['陈奕迅']!.complete([
      const CatalogEntry(id: '1', title: '过期结果'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('过期结果'), findsNothing);
    expect(find.widgetWithText(ListTile, '五月天'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    catalog.covers['五月天']!.complete([]);
    await tester.pump();
    expect(tester.takeException(), isNull);
    state.dispose();
  });

  testWidgets('home search debounces input and clears pending artwork', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final catalog = SearchCatalog();
    final state = CatalogState(await SharedPreferences.getInstance(), catalog);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: HomeScreen(state: state),
      ),
    );
    await tester.tap(find.text('搜歌手、专辑、歌单或歌名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '陈');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), '陈奕迅');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(catalog.covers.keys, ['陈奕迅']);
    expect(find.widgetWithText(ListTile, '陈奕迅'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    catalog.covers['陈奕迅']!.complete([
      const CatalogEntry(id: 'old', title: '过期结果'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('过期结果'), findsNothing);
    expect(find.text('试着搜索'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  for (final count in [3, 6]) {
    testWidgets('$count-song album clearly explains whether it can start', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final state = CatalogState(
        await SharedPreferences.getInstance(),
        AlbumCatalog(count),
      );
      final entry = CatalogEntry.fromJson({
        'source': 'itunes',
        'id': '1',
        'kind': 'album',
        'storefront': 'HK',
        'title': '测试专辑',
        'subtitle': '测试歌手',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: CatalogDetailScreen(state: state, entry: entry),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('开始挑战'));
      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('开始挑战'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed != null, count >= 4);
      if (count < 4) {
        expect(find.text('玩 测试歌手 歌手专场'), findsOneWidget);
      } else {
        expect(find.textContaining('本局 6 题'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    });
  }

  for (final kind in ['artist', 'album', 'playlist']) {
    testWidgets('$kind lists every track on the detail page', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = CatalogState(
        await SharedPreferences.getInstance(),
        AlbumCatalog(32),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: CatalogDetailScreen(
            state: state,
            entry: CatalogEntry(id: '1', title: '测试专场', kind: kind),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final index in [0, 31]) {
        final row = find.widgetWithText(ListTile, '歌曲 $index');
        await tester.scrollUntilVisible(row, 320);
        expect(
          find.descendant(of: row, matching: find.text('${index + 1}')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text('测试歌手')),
          findsOneWidget,
        );
      }
      expect(find.byType(BottomSheet), findsNothing);
    });
  }
}
