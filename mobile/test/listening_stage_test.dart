import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/music/clip_analysis.dart';
import 'package:riffrush/screens/catalog.dart' show catalogImage;
import 'package:riffrush/widgets/listening_stage.dart';
import 'package:riffrush/widgets/poster_backdrop.dart';
import 'package:riffrush/widgets/theme.dart';

void main() {
  testWidgets(
    'poster samples the left border even when two covers share a centre',
    (tester) async {
      await tester.runAsync(() async {
        for (final edge in [const Color(0xffecd18a), const Color(0xff073124)]) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          canvas.drawColor(Colors.red, BlendMode.src);
          canvas.drawRect(
            const Rect.fromLTWH(0, 0, 2, 32),
            Paint()..color = edge,
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(64, 32);
          picture.dispose();
          final url = 'https://covers.invalid/${edge.toARGB32()}';
          final provider = catalogImage(url);
          PaintingBinding.instance.imageCache.putIfAbsent(
            provider,
            () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image)),
            ),
          );
          expect(await samplePosterEdge(url), edge);
          await provider.evict();
        }
        expect(await samplePosterEdge(null), isNull);
      });
    },
  );

  testWidgets(
    'listening shows the entry and time, then presents the pick in place',
    (tester) async {
      var reveal = false, locked = false;
      var remaining = 8.4;
      late StateSetter update;
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 280,
                height: 172,
                child: StatefulBuilder(
                  builder: (_, set) {
                    update = set;
                    return ListeningStage(
                      entry: const CatalogEntry(id: "1", title: "歌手"),
                      waiting: false,
                      selected: locked ? 0 : null,
                      revealing: reveal,
                      correct: true,
                      remaining: remaining,
                      song: locked
                          ? (title: '晴天', artist: '周杰伦', artwork: null)
                          : null,
                      clip: null,
                      position: const Stream.empty(),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('歌手'), findsOneWidget);
      expect(find.text('晴天'), findsNothing);
      expect(find.bySemanticsLabel('还剩 9 秒'), findsOneWidget);
      expect(find.text('8.4'), findsNothing);
      final position = tester.getRect(find.byType(ListeningStage));
      update(() => remaining = 2.8);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('还剩 3 秒'), findsOneWidget);
      update(() => locked = true);
      await tester.pump();
      final poster = find.byWidgetPredicate(
        (w) => w is PosterBackdrop && w.style == PosterStyle.song,
      );
      final fade = find
          .ancestor(of: poster, matching: find.byType(FadeTransition))
          .first;
      double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
      expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 190));
      expect(opacity(), closeTo(.875, .005));
      expect(find.text('晴天'), findsOneWidget);
      expect(find.text('周杰伦'), findsOneWidget);
      expect(find.bySemanticsLabel('等待揭晓'), findsOneWidget);
      update(() => reveal = true);
      await tester.pump();
      expect(opacity(), closeTo(.875, .005));
      await tester.pump(const Duration(milliseconds: 190));
      expect(opacity(), 1);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('歌手'), findsNothing);
      expect(find.text('晴天'), findsOneWidget);
      expect(tester.getRect(find.byType(ListeningStage)), position);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'waveform follows real samples and player position; stationary audio does not drift',
    (tester) async {
      final positions = StreamController<Duration>.broadcast();
      addTearDown(positions.close);
      var clip = AudioClip(Uri(), List.filled(400, 0), 0);
      var reduce = false;
      late StateSetter update;
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: StatefulBuilder(
            builder: (_, set) {
              update = set;
              return MediaQuery(
                data: MediaQueryData(disableAnimations: reduce),
                child: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: SizedBox(
                      width: 128,
                      height: 128,
                      child: ListeningSignal(
                        clip: clip,
                        position: positions.stream,
                        active: true,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<Uint8List> pixels() async {
        late Uint8List result;
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final picture = await boundary.toImage();
          result = (await picture.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          picture.dispose();
        });
        return result;
      }

      final silence = await pixels();
      update(
        () => clip = AudioClip(
          Uri(),
          List.generate(400, (i) => .3 + (i % 7) / 10),
          0,
        ),
      );
      await tester.pumpAndSettle();
      final loud = await pixels();
      expect(listEquals(silence, loud), isFalse);
      positions.add(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      final playing = await pixels();
      expect(listEquals(loud, playing), isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(listEquals(playing, await pixels()), isTrue);
      update(() => reduce = true);
      await tester.pumpAndSettle();
      final still = await pixels();
      positions.add(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(listEquals(still, await pixels()), isTrue);
    },
  );
}
