import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/widgets/motion.dart';
import 'package:riffrush/widgets/theme.dart';

void main() {
  testWidgets('segments stay tappable with large text and reduced motion', (
    tester,
  ) async {
    var selected = 'all';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              textScaler: TextScaler.linear(1.6),
              disableAnimations: true,
            ),
            child: Center(
              child: SizedBox(
                width: 280,
                child: StatefulBuilder(
                  builder: (_, set) => StudioSegmented<String>(
                    selected: selected,
                    options: const {
                      'all': '全部榜单',
                      'artist': '歌手榜单',
                      'album': '专辑榜单',
                    },
                    onChanged: (value) => set(() => selected = value),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final artist = find.widgetWithText(TextButton, '歌手榜单');
    expect(tester.getSize(artist).height, greaterThanOrEqualTo(44));
    await tester.tap(artist);
    await tester.pump();
    final thumb = tester.widget<AnimatedAlign>(find.byType(AnimatedAlign));
    expect(thumb.duration, Duration.zero);
    expect(thumb.alignment, AlignmentDirectional.center);
    expect(selected, 'artist');
    expect(tester.takeException(), isNull);
  });

  testWidgets('outgoing scene keeps its state and never intercepts taps', (
    tester,
  ) async {
    var scene = 0, oldTaps = 0, newTaps = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, set) {
            update = set;
            return MotionSwap(
              child: SizedBox(
                key: ValueKey(scene),
                width: 200,
                height: 200,
                child: TextButton(
                  onPressed: scene == 0 ? () => oldTaps++ : () => newTaps++,
                  child: Text('scene $scene'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    update(() => scene = 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('scene 1'));
    expect(newTaps, 1);
    expect(oldTaps, 0);
    await tester.pumpAndSettle();
    expect(find.text('scene 0'), findsNothing);
  });
  testWidgets('progress interpolates and reduced-motion applies immediately', (
    tester,
  ) async {
    var value = .2, reduce = false;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, set) {
            update = set;
            return MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: SmoothProgress(value: value),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    update(() => value = .8);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      allOf(greaterThan(.2), lessThan(.8)),
    );
    await tester.pumpAndSettle();
    update(() {
      reduce = true;
      value = 1;
    });
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1,
    );
  });
}
