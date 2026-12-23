import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/home.dart';
import 'package:riffrush/screens/catalog.dart' show Artwork;
import 'package:riffrush/widgets/result_header.dart';
import 'package:riffrush/widgets/poster_backdrop.dart';
import 'package:riffrush/widgets/challenge_result.dart';
import 'package:riffrush/widgets/game_stage.dart';
import 'package:riffrush/widgets/theme.dart';

final captureEnabled = Platform.environment['RIFFRUSH_TEST_FONT'] != null;
ThemeData previewTheme() => riffTheme().copyWith(
  filledButtonTheme: FilledButtonThemeData(
    style: riffTheme().filledButtonTheme.style!.copyWith(
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: captureEnabled ? 'TestChinese' : null,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  ),
  textTheme: riffTheme().textTheme.apply(
    fontFamily: captureEnabled ? 'TestChinese' : null,
  ),
);
Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!captureEnabled) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final picture = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    final file = File('../artifacts/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    picture.dispose();
  });
}

void main() {
  setUpAll(() async {
    if (!captureEnabled) return;
    await (FontLoader('TestChinese')..addFont(
          File(
            Platform.environment['RIFFRUSH_TEST_FONT']!,
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
    await (FontLoader('BarlowCondensed')..addFont(
          rootBundle.load('assets/fonts/BarlowCondensed-BlackItalic.ttf'),
        ))
        .load();
    await (FontLoader('RushDisplay')..addFont(
          rootBundle.load('assets/fonts/BricolageGrotesque-ExtraBold.ttf'),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(320, 640),
  ]) {
    testWidgets(
      'result ${size.width} keeps replay fixed and groups secondary actions',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final large = size.width == 320;
        var replayed = 0, shared = 0, edited = 0, ranked = 0;
        final key = GlobalKey();
        final player = {
          'uid': 'one',
          'nickname': '旋律捕手',
          'avatar': 1,
          'ready': true,
          'loaded': true,
          'answered': true,
          'score': 8420,
          'correct': 8,
          'choice': 0,
          'elapsed': 35000,
          'correctElapsed': 18400,
        };
        await tester.pumpWidget(
          MaterialApp(theme: previewTheme(), home: const SizedBox()),
        );
        final context = tester.element(find.byType(SizedBox).last);
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/playlist_art/mixtape.webp'),
            context,
          ),
        );
        Rect? standardCardRect;
        for (final kind in ['artist', 'album', 'playlist']) {
          final shareKey = GlobalKey();
          final game = GameSnapshot.fromJson({
            'id': 'preview',
            'host': 'one',
            'phase': 'finished',
            'classicVersion': 3,
            'index': 9,
            'startsAt': 0,
            'deadline': 0,
            'serverNow': 1,
            'entry': {
              'id': '1',
              'source': 'itunes',
              'kind': kind,
              'storefront': 'HK',
              'title': {
                'artist': '周杰伦',
                'album': '自定义',
                'playlist': '千禧年华语',
              }[kind],
              'subtitle': kind == 'album' ? '许嵩' : '',
              'artwork': 'asset:assets/playlist_art/mixtape.webp',
            },
            'standing': {
              'previousRank': 15,
              'previousScore': 8000,
              'rank': kind == 'album'
                  ? 1
                  : kind == 'playlist'
                  ? 3
                  : 12,
              'personalBest': true,
              'opponents': 60,
              'beaten': 45,
            },
            'persisted': true,
            'saveError': false,
            'audio': List.generate(10, (_) => {'url': ''}),
            'players': [player],
            'results': [player],
          });
          final rounds = List.generate(10, (i) {
            final cover = [
              'mixtape',
              'mixtape',
              'arcade',
              'stage',
              'winter',
              'swing',
            ][i % 6];
            return RoundMemory(
              Track.fromJson({
                'id': '$i',
                'title': '歌曲 $i',
                'artist': '歌手',
                'artwork': 'asset:assets/playlist_art/$cover.webp',
                'previewUrl': '',
              }),
              i < 8 ? RoundOutcome.hit : RoundOutcome.miss,
              1300 + i * 200,
            );
          });
          final mine = {
            'gameId': 'preview',
            'uid': 'one',
            'nickname': '旋律捕手',
            'avatar': 1,
            'rank': kind == 'album'
                ? 1
                : kind == 'playlist'
                ? 3
                : 12,
            'score': 8600.8,
            'correct': 8,
            'setTitle': '我的最佳专场',
          };
          await tester.pumpWidget(
            MaterialApp(
              theme: previewTheme(),
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(large ? 1.4 : 1),
                ),
                child: RepaintBoundary(
                  key: key,
                  child: Scaffold(
                    appBar: AppBar(
                      title: const Text('挑战结算'),
                      leading: const Icon(Icons.close_rounded),
                    ),
                    body: SafeArea(
                      child: ChallengeResult(
                        game: game,
                        player: game.players.single,
                        nickname: '旋律捕手',
                        avatar: 1,
                        previousBest: 8000,
                        portrait: kind == 'artist'
                            ? Future.value('asset:assets/avatars/6.webp')
                            : null,
                        rounds: rounds,
                        board: Future.value(
                          Leaderboard.fromJson({
                            'entries': [
                              for (var r = 1; r <= 4; r++)
                                if (r == mine['rank'])
                                  mine
                                else
                                  {
                                    ...mine,
                                    'uid': 'other$r',
                                    'rank': r,
                                    'avatar': r,
                                    'nickname': '听友$r',
                                    'score':
                                        8600.8 +
                                        ((mine['rank'] as int) - r) * 30,
                                    'setTitle': '专场$r',
                                  },
                            ],
                            'mine': mine,
                          }),
                        ),

                        shareKey: shareKey,
                        onEdit: () => edited++,
                        onLeaderboard: () => ranked++,
                        onReplay: () => replayed++,
                        onShare: () => shared++,
                        onRetrySave: () {},
                        onRetryBoard: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(find.byKey(shareKey));
          if (kind == 'artist') {
            final art = find.byWidgetPredicate(
              (w) => w is PosterBackdrop && w.style == PosterStyle.result,
            );
            expect(
              tester.widget<PosterBackdrop>(art).url,
              'asset:assets/avatars/6.webp',
            );
            final header = tester.getRect(find.byType(ResultHeader));
            expect(tester.getRect(art), header);
          } else {
            standardCardRect ??= rect;
            expect(rect, standardCardRect);
          }
          expect(find.text('8,600.8'), findsOneWidget);
          expect(find.text('满分 10740'), findsOneWidget);
          expect(find.text('听友4'), findsNothing);
          expect(
            find.text('我的专场最佳 · 上升 ${15 - (mine['rank'] as int)} 名'),
            findsOneWidget,
          );
          final art = find.descendant(
            of: find.byType(ResultHeader),
            matching: find.byType(Artwork),
          );
          expect(
            art,
            findsNWidgets({'album': 1, 'artist': 2, 'playlist': 4}[kind]!),
          );
          expect(
            find.descendant(
              of: find.byKey(shareKey),
              matching: find.text('完整榜单'),
            ),
            findsNothing,
          );
          final button = find.widgetWithText(FilledButton, '再来一局');
          expect(tester.getRect(button).bottom, lessThanOrEqualTo(size.height));
          expect(find.text('修改我的昵称与头像'), findsNothing);
          expect(find.text('查看专场排行榜'), findsNothing);
          if (!large) {
            edited = ranked = shared = 0;
            final scroll = tester.state<ScrollableState>(
              find.byType(Scrollable).first,
            );
            // On a compact phone the taller artist portrait can push the recap
            // below a four-row board. The score, ranking and replay stay in view.
            final viewport = tester.getRect(find.byType(Scrollable).first);
            if (kind == 'artist' && size.width == 360) {
              expect(
                tester.getRect(find.text('我的专场最佳 · 上升 3 名')).bottom,
                lessThanOrEqualTo(viewport.bottom),
              );
              expect(
                scroll.position.maxScrollExtent,
                lessThan(
                  tester.getSize(find.widgetWithText(InkWell, '本局回顾')).height,
                ),
              );
            } else {
              expect(
                scroll.position.maxScrollExtent,
                0,
                reason: 'Core result should fit on normal phone screens',
              );
            }
            await tester.tap(find.byTooltip('修改昵称与头像'));
            expect(edited, 1);
            await tester.tap(find.text('完整榜单'));
            expect(ranked, 1);
            await tester.tap(find.byTooltip('分享战绩'));
            expect(shared, 1);
            await tester.pumpAndSettle();
            await capture(tester, key, 'result-$kind-${size.width.toInt()}');
          }
        }
        final button = find.widgetWithText(FilledButton, '再来一局');
        await tester.tap(button);
        expect(replayed, 1);
        await tester.ensureVisible(find.text('本局回顾'));
        await tester.tap(find.text('本局回顾'));
        await tester.pumpAndSettle();
        expect(find.text('这一局的歌'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'five-player finish shows room standings in server order before recap opens',
    (tester) async {
      final roster = List.generate(
        5,
        (i) => {
          'uid': '$i',
          'nickname': '听友$i',
          'avatar': i,
          'ready': true,
          'loaded': true,
          'answered': true,
          'score': i * 1000,
          'correct': i,
          'elapsed': 15000,
          'correctElapsed': i * 2000,
        },
      );
      final game = GameSnapshot.fromJson({
        'id': 'room',
        'code': '123456',
        'host': '0',
        'phase': 'finished',
        'index': 3,
        'startsAt': 0,
        'deadline': 0,
        'serverNow': 1,
        'persisted': true,
        'saveError': false,
        'entry': const CatalogEntry(id: '1', title: '测试专场').toJson(),
        'audio': List.filled(4, {'url': ''}),
        'players': roster,
        'results': roster.reversed.toList(),
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChallengeResult(
              game: game,
              player: game.players[2],
              nickname: '听友2',
              avatar: 2,
              previousBest: 0,
              rounds: const [],
              board: Future.value(Leaderboard.fromJson({'entries': []})),

              shareKey: GlobalKey(),
              onEdit: () {},
              onLeaderboard: () {},
              onReplay: () {},
              onShare: () {},
              onRetrySave: () {},
              onRetryBoard: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final standings = find.byType(RoomStandings);
      for (var i = 0; i < 5; i++) {
        expect(
          find.descendant(
            of: standings,
            matching: find.text(i == 2 ? '听友2 · 你' : '听友$i'),
          ),
          findsOneWidget,
        );
      }
      expect(
        tester.getTopLeft(find.text('听友4')).dy,
        lessThan(tester.getTopLeft(find.text('听友0')).dy),
      );
      expect(find.text('0/4 答对 · 均时 —'), findsOneWidget);
      expect(find.text('4/4 答对 · 均时 2.00s'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'home shows main choices without scrolling; intro ends and respects reduced motion',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({'nickname': '旋律捕手'});
      final state = AppState(await SharedPreferences.getInstance());
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: previewTheme(),
          home: RepaintBoundary(
            key: key,
            child: LaunchGate(child: HomeScreen(state: state)),
          ),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('进入 RiffRush'), findsOneWidget);
      if (captureEnabled) {
        for (var i = 0; i < 31; i++) {
          await capture(
            tester,
            key,
            'intro-1.5/${i.toString().padLeft(3, '0')}',
          );
          await tester.pump(const Duration(milliseconds: 33));
        }
      }
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('进入 RiffRush'), findsNothing);
      expect(tester.getRect(find.text('收藏的专场')).bottom, lessThan(734));
      await capture(tester, key, 'home-1.5-mobile');
      await tester.tap(find.text('收藏的专场'));
      await tester.pumpAndSettle();
      expect(find.text('在歌手或专辑专场点爱心，就能收藏到这里。'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LaunchGate(child: const Text('Home')),
          ),
        ),
      );
      await tester.pump();
      expect(find.bySemanticsLabel('进入 RiffRush'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );
}
