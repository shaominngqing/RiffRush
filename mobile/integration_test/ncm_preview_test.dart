import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:riffrush/music/session_playback.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'anonymous NetEase previews play ten full questions per session',
    (tester) async {
      const manifestUrl = String.fromEnvironment('NCM_MANIFEST_URL');
      final response = await http.get(Uri.parse(manifestUrl));
      expect(response.statusCode, 200);
      final sessions =
          (jsonDecode(response.body) as Map<String, dynamic>)['sessions']
              as List;
      expect(sessions, isNotEmpty);
      for (final session in sessions) {
        final tracks = session['tracks'] as List;
        expect(tracks.length, 10);
        expect(tracks.map((t) => t['id']).toSet().length, 10);
        final playback = SessionPlayback();
        final opening = Completer<void>();
        final elapsed = Stopwatch()..start();
        final loadedMs = <int>[];
        var firstThreeMs = 0;
        try {
          await playback.player.setVolume(0);
          final preparation = playback.prepareAll(
            tracks.map((t) => t['url'] as String).toList(),
            (count) async {
              loadedMs.add(elapsed.elapsedMilliseconds);
              if (count == 3) {
                firstThreeMs = elapsed.elapsedMilliseconds;
                opening.complete();
              }
            },
          );
          unawaited(
            preparation.catchError((Object error, StackTrace stack) {
              if (!opening.isCompleted) opening.completeError(error, stack);
            }),
          );
          await opening.future.timeout(const Duration(seconds: 150));
          for (var index = 0; index < 10; index++) {
            // The game pauses its question clock until the next clip is ready.
            if (playback.clips.length <= index) await preparation;
            final clip = playback.clips[index];
            expect(clip.peaks.toSet().length, greaterThan(20));
            expect(
              clip.startMs + 10000,
              lessThanOrEqualTo(clip.peaks.length * 50),
            );
            final switchTime = Stopwatch()..start();
            await playback.select(index);
            final switchMs = switchTime.elapsedMilliseconds;
            await playback
                .play(Duration.zero)
                .timeout(const Duration(seconds: 20));
            expect(
              playback.player.position.inMilliseconds,
              greaterThanOrEqualTo(9500),
            );
            // ignore: avoid_print
            print(
              'NCM_QUESTION ${jsonEncode({'round': session['round'], 'artist': session['name'], 'index': index + 1, 'id': tracks[index]['id'], 'title': tracks[index]['title'], 'switchMs': switchMs, 'playedMs': playback.player.position.inMilliseconds, 'waveformBins': clip.peaks.length})}',
            );
          }
          await preparation;
          // ignore: avoid_print
          print(
            'NCM_SESSION ${jsonEncode({'round': session['round'], 'artist': session['name'], 'questions': 10, 'firstThreeMs': firstThreeMs, 'loadedMs': loadedMs, 'totalMs': elapsed.elapsedMilliseconds})}',
          );
        } finally {
          await playback.dispose();
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
