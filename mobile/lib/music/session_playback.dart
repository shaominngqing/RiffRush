import 'dart:math';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'audio_cache_native.dart'
    if (dart.library.js_interop) 'audio_cache_web.dart';
import 'clip_analysis.dart';
import 'audio_log.dart';

/// Three clips prime the opening; later clips continue preparing during play.
/// During answer reveal, prime the next local file in the same player.
class SessionPlayback {
  final AudioPlayer player;
  final int clipSeconds;
  int firstIndex;
  int _generation = 0;
  final int _seed;
  final bool legacyStart;
  final bool allowShortClip;
  final Future<int> Function(int index, int proposedMs)? shareStart;
  SessionPlayback({
    AudioPlayer? player,
    this.clipSeconds = 10,
    this.firstIndex = 0,
    String? gameId,
    this.legacyStart = false,
    this.allowShortClip = false,
    this.shareStart,
  }) : _seed =
           gameId?.codeUnits.fold<int>(
             0,
             (hash, c) => (hash * 31 + c) & 0x7fffffff,
           ) ??
           Random().nextInt(0x7fffffff),
       player = player ?? AudioPlayer();
  Future<void> _selectionQueue = Future.value();
  Future<void>? _selection;
  int _selecting = -1;
  final cache = AudioCache();
  final clips = <AudioClip>[];
  // The server expects an exclusive round index, including rounds already past.
  int get bufferedUntil => firstIndex + clips.length;
  AudioClip clipAt(int index) => clips[index - firstIndex];
  int selected = -1;
  bool disposed = false;
  Future<void>? preparation;
  void invalidateFrom(int index) {
    _generation++;
    if (index <= bufferedUntil) cache.cancelDownload();
    if (index < bufferedUntil) clips.length = max(0, index - firstIndex);
    if (_selecting >= index) _selection = null;
    if (selected >= index) selected = -1;
  }

  void resumeAt(int index) {
    if (index <= bufferedUntil) return;
    invalidateFrom(firstIndex);
    firstIndex = index;
  }

  Future<void> prepareAll(
    List<String> urls,
    Future<void> Function(int) progress,
  ) {
    return preparation = _prepareAll(urls, progress);
  }

  Future<void> _prepareAll(
    List<String> urls,
    Future<void> Function(int) progress,
  ) async {
    final generation = _generation;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    // Sequential extraction avoids exhausting Android hardware decoders.
    for (var i = bufferedUntil; i < urls.length; i++) {
      if (disposed || generation != _generation) return;
      Future<AudioClip> load() => cache.load(urls[i], i, (peaks) async {
        if (disposed || generation != _generation) return 0;
        try {
          if (legacyStart) return audibleStart(peaks);
          if (allowShortClip && peaks.length < clipSeconds * 20) return 0;
          final start = randomAudibleStart(peaks, clipSeconds, _seed + i);
          return shareStart == null ? start : await shareStart!(i, start);
        } on StateError {
          throw AudioPreparationFailure(i, 'analysis');
        }
      });
      late final AudioClip clip;
      try {
        clip = await load();
      } on AudioPreparationFailure catch (e) {
        if (!['decode', 'waveform', 'analysis'].contains(e.stage)) rethrow;
        if (disposed || generation != _generation) return;
        clip = await load();
      }
      if (disposed || generation != _generation) return;
      clips.add(clip);
      await progress(bufferedUntil);
    }
  }

  Future<void> select(int index) {
    if (disposed) return Future.value();
    // HTTP snapshots and WebSocket updates can request the same next track
    // while its native decoder is still opening. Share that operation.
    if (_selection != null && _selecting == index) return _selection!;
    if (_selection == null && selected == index) return Future.value();
    final clip = clipAt(index);
    _selecting = index;
    final request = _selectionQueue.then((_) async {
      if (disposed) return;
      await player.pause();
      if (disposed) return;
      if (index < firstIndex ||
          index >= bufferedUntil ||
          !identical(clip, clipAt(index))) {
        return;
      }
      await player.setAudioSource(
        ClippingAudioSource(
          child: AudioSource.uri(clip.uri),
          start: Duration(milliseconds: clip.startMs),
          end: allowShortClip && clip.peaks.length < clipSeconds * 20
              ? null
              : Duration(milliseconds: clip.startMs + clipSeconds * 1000),
        ),
      );
      if (index >= firstIndex &&
          index < bufferedUntil &&
          identical(clip, clipAt(index))) {
        selected = index;
      }
    });
    _selection = request;
    // Each caller receives its own error; the queue remains usable for retry.
    _selectionQueue = request
        .then<void>((_) {}, onError: (Object e, StackTrace st) {})
        .whenComplete(() {
          if (identical(_selection, request)) _selection = null;
        });
    return request;
  }

  Future<void> play(Duration position) async {
    // Freshly primed clips are already at zero; avoid a redundant decoder seek.
    if (position.inMilliseconds > 100) await player.seek(position);
    await player.play();
  }

  Future<void> replay() async {
    await player.pause();
    await player.seek(Duration.zero);
    // play() completes at the end of the clip, not when playback starts.
    await player.play();
  }

  Future<void> pause() => player.pause();
  Future<void> dispose() async {
    disposed = true;
    await player.dispose();
    // Let in-flight extraction finish before removing its temporary file.
    try {
      await preparation;
    } catch (_) {
      /* The preparation screen already reports the error. */
    }
    await cache.dispose();
  }
}
