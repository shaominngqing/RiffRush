import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/music/clip_analysis.dart';
import 'package:riffrush/screens/catalog.dart' show Artwork;
import 'package:riffrush/widgets/game_stage.dart';
import 'package:riffrush/widgets/score_flight.dart';
import 'package:riffrush/widgets/poster_backdrop.dart';
import 'package:riffrush/widgets/theme.dart';

void main() {
  setUpAll(() async {
    final path = Platform.environment['RIFFRUSH_TEST_FONT'];
    if (path != null) {
      final loader = FontLoader('TestChinese')
        ..addFont(File(path).readAsBytes().then(ByteData.sublistView));
      await loader.load();
      await (FontLoader('BarlowCondensed')..addFont(
            rootBundle.load('assets/fonts/BarlowCondensed-BlackItalic.ttf'),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  testWidgets(
    'mobile answers keep their positions through lock-in, correct and wrong reveals',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      const covers = [
        'asset:assets/theme_art/quiz-mp3.webp',
        'asset:assets/theme_art/jazz.webp',
        'asset:assets/theme_art/pop.webp',
        'asset:assets/theme_art/rock.webp',
      ];
      var reveal = false;
      int? selected;
      late StateSetter update;
      Future<void> capture(String name) async {
        if (Platform.environment['RIFFRUSH_TEST_FONT'] == null) return;
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final picture = await boundary.toImage(pixelRatio: 2);
          final bytes = await picture.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final file = File('../artifacts/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          picture.dispose();
        });
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme().copyWith(
            textTheme: riffTheme().textTheme.apply(
              fontFamily: Platform.environment['RIFFRUSH_TEST_FONT'] == null
                  ? null
                  : 'TestChinese',
            ),
          ),
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('经典挑战'),
                leading: const Icon(Icons.close),
              ),
              body: StatefulBuilder(
                builder: (_, set) {
                  update = set;
                  return GameStage(
                    entry: const CatalogEntry(id: '1', title: '周杰伦'),
                    index: 3,
                    score: reveal ? 3480.6 : 2600,
                    award: reveal
                        ? (elapsed: 1594, base: 840.6, combo: 40, perfect: 0)
                        : null,
                    streak: reveal ? 4 : 3,
                    options: const ['晴天', '说好的幸福呢', '七里香', '夜曲'],
                    optionArtwork: covers,
                    optionArtists: const ['周杰伦', '嘉宾歌手', '周杰伦', '周杰伦'],
                    selected: selected,
                    correct: reveal ? 0 : null,
                    revealing: reveal,
                    waiting: false,
                    enabled: selected == null,
                    remaining: 8.4,
                    feedback: reveal
                        ? '+880.6'
                        : selected == null
                        ? ''
                        : '1.60s',
                    detail: reveal
                        ? '1.594s'
                        : selected == null
                        ? ''
                        : '已锁定',
                    track: reveal
                        ? Track.fromJson({
                            'id': '1',
                            'title': '晴天',
                            'artist': '周杰伦',
                            'artwork': '',
                            'previewUrl': '',
                          })
                        : null,
                    clip: AudioClip(
                      Uri(),
                      List.generate(600, (i) => (i % 17) / 20),
                      0,
                    ),
                    position: Stream.value(const Duration(milliseconds: 1600)),
                    onAnswer: (value) => set(() => selected = value),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final artwork = find.descendant(
        of: find.byType(AnswerTile),
        matching: find.byType(Artwork),
      );
      expect(
        tester.widgetList<Artwork>(artwork).map((art) => art.url),
        orderedEquals(covers),
      );
      expect(find.text('A'), findsNothing);
      final posterCover = find.byWidgetPredicate(
        (w) => w is PosterBackdrop && w.style == PosterStyle.song,
      );
      expect(posterCover, findsNothing);
      final before = tester.getRect(find.byType(AnswerTile).last);
      expect(before.bottom, lessThanOrEqualTo(800));

      final tile = tester.getRect(find.byType(AnswerTile).first);
      final finger = Offset(tile.right - 20, tile.center.dy + 8);
      await tester.tapAt(finger);
      await tester.pump();
      expect(find.textContaining('已锁定'), findsWidgets);
      expect(tester.getRect(find.byType(AnswerTile).last), before);
      expect(tester.widget<PosterBackdrop>(posterCover).url, covers[0]);
      update(() => reveal = true);
      await tester.pump();
      final flight = find.byType(ScoreFlight);
      expect(
        tester.getTopLeft(flight) + tester.widget<ScoreFlight>(flight).origin,
        finger,
      );
      final score = find.byKey(const ValueKey('flight-0'));
      final gainStyle = tester.widget<Text>(score).style!;
      expect(gainStyle.fontFamily, 'BarlowCondensed');
      expect(gainStyle.fontStyle, FontStyle.italic);
      expect(gainStyle.fontSize, 36);
      final totalScale = find.descendant(
        of: find.byKey(const ValueKey(3480.6)),
        matching: find.byType(Transform),
      );
      final startY = tester.getCenter(score).dy;
      for (var frame = 0; frame < 38; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (Platform.environment['RIFFRUSH_FLIGHT_PREVIEW'] == '1') {
          await capture(
            'score-flight-frames/${frame.toString().padLeft(2, '0')}',
          );
        }
        if (frame == 4) {
          expect(
            tester.widget<Transform>(totalScale).transform.getMaxScaleOnAxis(),
            closeTo(1.16, .001),
          );
        }
        if (frame == 10) {
          expect(tester.getCenter(score).dy, lessThan(startY - 45));
          expect(find.byKey(const ValueKey('flight-1')), findsOneWidget);
        }
      }
      expect(score, findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('3480.6'), findsOneWidget);
      expect(tester.widget<Text>(find.text('3480.6')).style!.fontSize, 28);
      expect(
        tester.widget<Transform>(totalScale).transform.getMaxScaleOnAxis(),
        1,
      );
      expect(tester.getRect(find.byType(AnswerTile).last), before);
      expect(tester.takeException(), isNull);

      update(() => selected = 1);
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(ScoreFlight), findsNothing);
      expect(tester.getRect(find.byType(AnswerTile).last), before);
      await tester.pumpAndSettle();
      expect(tester.widget<PosterBackdrop>(posterCover).url, covers[1]);
      expect(find.text('嘉宾歌手'), findsOneWidget);
      expect(find.bySemanticsLabel('答错了'), findsOneWidget);
      for (final noPick in <int?>[null, -1]) {
        update(() => selected = noPick);
        await tester.pumpAndSettle();
        expect(tester.widget<PosterBackdrop>(posterCover).url, covers[0]);
      }
      update(() {
        selected = null;
        reveal = false;
      });
      await tester.pumpAndSettle();
      expect(posterCover, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'opening countdown follows the start time and clears for the first tap',
    (tester) async {
      var answers = 0;
      Future<void> render(int index, double seconds, {bool waiting = true}) =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: GameStage(
                  entry: const CatalogEntry(id: '1', title: '开场'),
                  index: index,
                  score: 0,
                  streak: 0,
                  options: const ['北', '南', '东', '西'],
                  selected: null,
                  correct: null,
                  revealing: false,
                  waiting: waiting,
                  enabled: !waiting,
                  remaining: seconds,
                  feedback: '',
                  detail: '',
                  track: null,
                  clip: null,
                  position: const Stream.empty(),
                  onAnswer: (_) => answers++,
                ),
              ),
            ),
          );
      for (final seconds in [2.99, 2.0, .001]) {
        await render(0, seconds);
        expect(
          find.bySemanticsLabel('距离开场还有 ${seconds.ceil()} 秒'),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('北'));
      expect(answers, 0);
      await render(0, 10, waiting: false);
      expect(find.bySemanticsLabel('距离开场还有 1 秒'), findsNothing);
      await tester.tap(find.text('北'));
      expect(answers, 1);
      await render(1, .7);
      expect(find.bySemanticsLabel('距离开场还有 1 秒'), findsNothing);
    },
  );
  testWidgets('small phone with large text keeps every answer accessible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: riffTheme(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: GameStage(
              entry: const CatalogEntry(id: '1', title: '很长的歌手专场名称'),
              index: 9,
              score: 8200,
              streak: 4,
              options: const ['说好的幸福呢', '夜的第七章', '听见下雨的声音', '给我一首歌的时间'],
              selected: null,
              correct: null,
              revealing: false,
              waiting: false,
              enabled: true,
              remaining: 6.0,
              feedback: '',
              detail: '',
              track: null,
              clip: null,
              position: const Stream.empty(),
              onAnswer: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('给我一首歌的时间'));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'timeout reveals the song without selecting an answer or celebrating',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameStage(
              entry: const CatalogEntry(id: '1', title: '超时揭晓'),
              index: 2,
              score: 1234.5,
              streak: 0,
              options: const ['晴天', '七里香', '夜曲', '稻香'],
              selected: null,
              correct: 2,
              revealing: true,
              waiting: false,
              enabled: false,
              remaining: 0,
              award: (elapsed: 10000, base: 0, combo: 0, perfect: 0),
              feedback: '',
              detail: '',
              track: null,
              clip: null,
              position: const Stream.empty(),
              onAnswer: (_) => fail('timeout accepted a tap'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('超时未答 · 0 分'), findsOneWidget);
      expect(find.text('夜曲'), findsNWidgets(2));
      final tiles = tester.widgetList<AnswerTile>(find.byType(AnswerTile));
      expect(tiles.any((tile) => tile.selected), isFalse);
      expect(tiles.singleWhere((tile) => tile.correct).title, '夜曲');
      expect(find.text('正确答案'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is StudioIcon && w.mark == StudioMark.ready && w.color == gold,
        ),
        findsOneWidget,
      );
      expect(find.byType(ScoreFlight), findsNothing);
      expect(find.text('1234.5'), findsOneWidget);
    },
  );
  testWidgets(
    'answers shake or pulse once and accept taps during a song change',
    (tester) async {
      var taps = 0;
      Future<void> render(int round, {bool? result, bool reduce = false}) =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: MediaQuery(
                    data: MediaQueryData(disableAnimations: reduce),
                    child: SizedBox(
                      width: 300,
                      child: AnswerTile(
                        round: round,

                        title: '歌曲 $round',
                        height: 64,
                        selected: result != null,
                        correct: result == true,
                        wrong: result == false,
                        enabled: result == null,
                        onTapDown: (_) {},
                        onTap: () => taps++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
      final surface = find.descendant(
        of: find.byType(AnswerTile),
        matching: find.byType(InkWell),
      );
      await render(0);
      final rest = tester.getRect(surface);
      await render(0, result: false);
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getCenter(surface).dx, greaterThan(rest.center.dx + 3));
      await tester.pumpAndSettle();
      expect(tester.getRect(surface), rest);
      await render(1);
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.text('歌曲 0'), findsOneWidget);
      expect(find.text('歌曲 1'), findsOneWidget);
      await tester.tap(surface);
      expect(taps, 1);
      await tester.pumpAndSettle();
      expect(find.text('歌曲 0'), findsNothing);
      await render(1, result: true);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getRect(surface).width, greaterThan(rest.width + 2));
      await tester.pumpAndSettle();
      expect(tester.getRect(surface), rest);
      await render(2, reduce: true);
      await render(2, result: false, reduce: true);
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getRect(surface), rest);
      expect(find.bySemanticsLabel('歌曲 2，回答错误'), findsOneWidget);
    },
  );
}
