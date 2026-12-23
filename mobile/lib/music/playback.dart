import 'dart:async';
import 'session_playback.dart';

abstract interface class MusicPlayback {
  Future<void> prepare(String source, String resource);
  Future<void> play([Duration position = Duration.zero]);
  Future<void> stop();
  Future<void> dispose();
}

class PreviewPlayback implements MusicPlayback {
  SessionPlayback? _active;

  @override
  Future<void> prepare(String source, String resource) async {
    final previous = _active;
    final session = _active = SessionPlayback(allowShortClip: true);
    if (previous != null) unawaited(previous.dispose());
    await session.prepareAll([resource], (_) async {});
    if (identical(_active, session)) await session.select(0);
  }

  @override
  Future<void> play([Duration position = Duration.zero]) async {
    final session = _active;
    if (session == null) return;
    await session.player.seek(position);
    if (identical(_active, session)) await session.player.play();
  }

  @override
  Future<void> stop() async {
    final session = _active;
    _active = null;
    await session?.dispose();
  }

  @override
  Future<void> dispose() => stop();
}
