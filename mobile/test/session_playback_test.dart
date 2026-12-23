import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:riffrush/music/clip_analysis.dart';
import 'package:riffrush/music/session_playback.dart';

class DelayedPlayer extends Fake implements AudioPlayer {
  late ClippingAudioSource clip;
  final seeks = <Duration?>[];
  int plays = 0;
  @override
  Future<void> seek(Duration? position, {int? index}) async {
    seeks.add(position);
  }

  @override
  Future<void> play() async {
    plays++;
  }

  final loads = <Completer<Duration?>>[];
  @override
  Future<void> pause() async {}
  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) {
    clip = source as ClippingAudioSource;
    final load = Completer<Duration?>();
    loads.add(load);
    return load.future;
  }
}

void main() {
  test('each replay starts at zero inside the same trimmed snippet', () async {
    for (final seconds in [1, 3, 10]) {
      final player = DelayedPlayer();
      final playback = SessionPlayback(player: player, clipSeconds: seconds);
      playback.clips.add(AudioClip(Uri.parse('file:///song.m4a'), [], 750));
      final loaded = playback.select(0);
      await Future<void>.delayed(Duration.zero);
      player.loads.single.complete(Duration(seconds: seconds));
      await loaded;
      expect(player.clip.start, const Duration(milliseconds: 750));
      expect(player.clip.end, Duration(milliseconds: 750 + seconds * 1000));
      await playback.replay();
      await playback.replay();
      expect(player.loads.length, 1);
      expect(player.seeks, [Duration.zero, Duration.zero]);
      expect(player.plays, 2);
    }
  });
  test(
    'repeated snapshots share one native load; different tracks wait for it',
    () async {
      final player = DelayedPlayer();
      final playback = SessionPlayback(player: player);
      playback.clips.addAll(
        List.generate(
          2,
          (i) => AudioClip(Uri.parse('file:///clip$i.m4a'), [], 0),
        ),
      );
      final first = playback.select(0);
      expect(identical(first, playback.select(0)), isTrue);
      final next = playback.select(1);
      await Future<void>.delayed(Duration.zero);
      expect(player.loads.length, 1);
      player.loads[0].complete(const Duration(seconds: 10));
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(player.loads.length, 2);
      player.loads[1].complete(const Duration(seconds: 10));
      await next;
      await Future<void>.delayed(Duration.zero);
      await playback.select(1);
      expect(player.loads.length, 2);
      expect(playback.selected, 1);
    },
  );
  test(
    'a failed preload reaches caller and the same track can retry',
    () async {
      final player = DelayedPlayer();
      final playback = SessionPlayback(player: player);
      playback.clips.add(AudioClip(Uri.parse('file:///clip.m4a'), [], 0));
      final first = playback.select(0);
      final error = expectLater(first, throwsStateError);
      await Future<void>.delayed(Duration.zero);
      player.loads.single.completeError(StateError('decoder failed'));
      await error;
      await Future<void>.delayed(Duration.zero);
      final retry = playback.select(0);
      await Future<void>.delayed(Duration.zero);
      expect(player.loads.length, 2);
      player.loads.last.complete(const Duration(seconds: 10));
      await retry;
      expect(playback.selected, 0);
    },
  );
}
