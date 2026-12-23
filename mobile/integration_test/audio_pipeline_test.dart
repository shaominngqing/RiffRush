import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:riffrush/music/playback.dart';
import 'package:riffrush/music/session_playback.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('bundled answer cue loads through the native asset cache', (
    tester,
  ) async {
    final player = AudioPlayer();
    try {
      final duration = await player.setAsset('assets/sounds/hit.wav');
      expect(duration, isNotNull);
      expect(duration!.inMilliseconds, greaterThan(0));
      await player.setVolume(0);
      await player.play().timeout(const Duration(seconds: 5));
      expect(player.processingState, ProcessingState.completed);
    } finally {
      await player.dispose();
    }
  });
  testWidgets('native cache, silence trim, waveform and local switch', (
    tester,
  ) async {
    // A known 3 s silent prefix plus 12 s tone, served entirely on this device.
    const rate = 16000, count = rate * 15;
    final bytes = ByteData(44 + count * 2);
    void text(int at, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes.setUint8(at + i, value.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    bytes.setUint32(4, bytes.lengthInBytes - 8, Endian.little);
    text(8, 'WAVEfmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, rate, Endian.little);
    bytes.setUint32(28, rate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    text(36, 'data');
    bytes.setUint32(40, count * 2, Endian.little);
    for (var n = rate * 3; n < count; n++) {
      bytes.setInt16(
        44 + n * 2,
        (sin(n * 2 * pi * 440 / rate) * 16000).round(),
        Endian.little,
      );
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requests = 0;
    server.listen((request) {
      requests++;
      if (request.uri.path == '/short.wav') {
        final short = ByteData.sublistView(
          Uint8List.fromList(bytes.buffer.asUint8List(0, 44 + rate * 2)),
        );
        short.setUint32(4, short.lengthInBytes - 8, Endian.little);
        short.setUint32(40, rate * 2, Endian.little);
        short.buffer
            .asUint8List(44)
            .setAll(0, bytes.buffer.asUint8List(44 + 3 * rate * 2, rate * 2));
        request.response.add(short.buffer.asUint8List());
      } else {
        request.response.add(bytes.buffer.asUint8List());
      }
      request.response.close();
    });
    final playback = SessionPlayback();
    try {
      final url = 'http://127.0.0.1:${server.port}/tone.wav';
      await playback.prepareAll(List.filled(10, url), (_) async {});
      expect(playback.clips.length, 10);
      expect(requests, 10);
      for (final clip in playback.clips) {
        expect(clip.startMs, inInclusiveRange(2950, 5050));
      }
      expect(
        playback.clips.map((clip) => clip.startMs).toSet().length,
        greaterThan(1),
      );
      // Header bytes must never appear as waveform amplitudes.
      expect(playback.clips.first.peaks.take(50).reduce(max), lessThan(.001));
      expect(playback.clips.first.peaks.skip(70).first, greaterThan(.3));
      final shared = SessionPlayback(
        clipSeconds: 3,
        gameId: 'test-room',
        shareStart: (index, proposedMs) async {
          expect(index, 0);
          expect(proposedMs, inInclusiveRange(2950, 12050));
          return 9500;
        },
      );
      try {
        await shared.prepareAll([url], (_) async {});
        expect(shared.clips.single.startMs, 9500);
      } finally {
        await shared.dispose();
      }
      final detail = PreviewPlayback();
      try {
        await detail.prepare('itunes', url);
        await detail.stop();
        await detail.prepare(
          'itunes',
          url.replaceFirst('tone.wav', 'short.wav'),
        );
        await detail.play().timeout(const Duration(seconds: 4));
      } finally {
        await detail.dispose();
      }
      // No network is available after preparation; the next tracks still play.
      await server.close(force: true);
      await playback.player.setVolume(0);
      for (var index = 0; index < 10; index++) {
        await playback.select(index);
        unawaited(playback.play(Duration.zero));
        await playback.player.positionStream
            .firstWhere((p) => p.inMilliseconds >= 200)
            .timeout(const Duration(seconds: 3));
        expect(
          playback.player.position.inMilliseconds,
          greaterThanOrEqualTo(200),
        );
        await playback.pause();
      }
      // ignore: avoid_print
      print(
        'AUDIO PASS: ten cached tracks, start=${playback.clips.first.startMs}ms, real peaks, all ten play after HTTP shutdown',
      );
    } finally {
      await playback.dispose();
      await server.close(force: true);
    }
  });
  testWidgets(
    'real iTunes AAC decodes to a non-synthetic waveform and plays locally',
    (tester) async {
      const base = String.fromEnvironment('API_BASE_URL');
      final response = await http.post(
        Uri.parse('$base/catalog/tracks'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'source': 'itunes',
          'storefront': 'HK',
          'kind': 'artist',
          'id': '300117743',
        }),
      );
      expect(response.statusCode, 200);
      final tracks =
          (jsonDecode(response.body) as Map<String, dynamic>)['tracks'] as List;
      final playback = SessionPlayback();
      try {
        await playback.prepareAll([
          tracks.first['previewUrl'] as String,
        ], (_) async {});
        final clip = playback.clips.single;
        expect(clip.peaks.toSet().length, greaterThan(20));
        expect(clip.startMs + 10000, lessThanOrEqualTo(clip.peaks.length * 50));
        await playback.player.setVolume(0);
        await playback.select(0);
        unawaited(playback.play(Duration.zero));
        await playback.player.positionStream
            .firstWhere((p) => p.inMilliseconds >= 200)
            .timeout(const Duration(seconds: 3));
        // ignore: avoid_print
        print(
          'ITUNES AAC PASS: ${tracks.first['title']}, ${clip.peaks.length} real bins, start=${clip.startMs}ms, local playback',
        );
      } finally {
        await playback.dispose();
      }
    },
  );
}
