import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/music/clip_analysis.dart';

void main() {
  test(
    'new games vary the excerpt while keeping the same question reproducible',
    () {
      final peaks = List.filled(600, .5);
      final starts = {
        for (var seed = 0; seed < 40; seed++)
          randomAudibleStart(peaks, 10, seed),
      };
      expect(starts.any((ms) => ms < 5000), isTrue);
      expect(starts.any((ms) => ms > 15000), isTrue);
      expect(starts.every((ms) => ms >= 0 && ms + 10000 <= 30000), isTrue);
      expect(
        randomAudibleStart(peaks, 10, 42),
        randomAudibleStart(peaks, 10, 42),
      );
    },
  );

  test('short snippets use clear passages on either side of a quiet break', () {
    final peaks = [
      ...List.filled(60, .001),
      ...List.filled(60, .5),
      ...List.filled(180, 0.0),
      ...List.filled(60, .4),
    ]..[0] = 1;
    final starts = {
      for (var seed = 0; seed < 40; seed++) randomAudibleStart(peaks, 3, seed),
    };
    expect(starts, containsAll([3000, 15000]));
    for (final ms in starts) {
      final i = ms ~/ 50;
      expect(peaks[i], greaterThan(.1));
      expect(
        peaks.skip(i).take(60).where((p) => p > .1).length,
        greaterThanOrEqualTo(57),
      );
    }
  });

  test('natural pauses still leave more than one recognizable passage', () {
    final phrase = [
      ...List.filled(24, .5),
      ...List.filled(12, .001),
      ...List.filled(24, .5),
    ];
    final peaks = [...phrase, ...List.filled(60, 0.0), ...phrase];
    peaks[132] = 0;
    final starts = [
      for (var seed = 0; seed < 40; seed++) randomAudibleStart(peaks, 3, seed),
    ];
    expect(starts.any((ms) => ms < 3000), isTrue);
    expect(starts.any((ms) => ms >= 6000), isTrue);
  });

  test(
    'the selected duration determines which sources and windows can play',
    () {
      expect(randomAudibleStart(List.filled(20, .3), 1, 19), 0);
      expect(
        randomAudibleStart(
          [...List.filled(80, 0.0), ...List.filled(20, .5)],
          1,
          8,
        ),
        4000,
      );
      expect(
        () => randomAudibleStart(List.filled(60, .5), 10, 8),
        throwsStateError,
      );
      expect(
        () => randomAudibleStart(List.filled(600, 0.0)..[100] = 1, 3, 8),
        throwsStateError,
      );
    },
  );

  test(
    'skip silent and quiet leading audio, preserve a contiguous ten seconds',
    () {
      final peaks = [
        ...List.filled(40, 0.0),
        ...List.filled(20, .001),
        ...List.filled(260, .5),
      ];
      expect(audibleStart(peaks), greaterThanOrEqualTo(2950));
      expect(audibleStart(peaks), lessThanOrEqualTo(3050));
      expect(audibleStart(List.filled(600, .4)), 0);
    },
  );
  test(
    'a click is not the start of music; all-silent or short audio is rejected',
    () {
      final peaks = List.filled(320, 0.0)..[0] = 1;
      for (var i = 60; i < 320; i++) {
        peaks[i] = .5;
      }
      expect(audibleStart(peaks), greaterThanOrEqualTo(2950));
      expect(() => audibleStart(List.filled(600, 0)), throwsStateError);
      expect(() => audibleStart(List.filled(80, .5)), throwsStateError);
    },
  );
}
