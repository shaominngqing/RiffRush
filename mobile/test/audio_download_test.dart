import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riffrush/music/audio_download.dart';
import 'package:riffrush/music/audio_log.dart';

void main() {
  final logs = <Map<String, dynamic>>[];
  late DebugPrintCallback originalPrint;
  void captureLogs() {
    logs.clear();
    originalPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message?.startsWith('[RiffRush audio] ') ?? false) {
        logs.add(
          jsonDecode(message!.substring('[RiffRush audio] '.length))
              as Map<String, dynamic>,
        );
      }
    };
  }

  tearDown(() => debugPrint = originalPrint);

  testWidgets(
    'HTTP failure retries once and records recovery without media URL',
    (tester) async {
      captureLogs();
      var attempts = 0;
      final client = MockClient(
        (_) async => ++attempts == 1
            ? http.Response('', 503)
            : http.Response.bytes([1, 2, 3], 200),
      );
      final result = downloadAudio(
        client,
        'https://audio.example/secret?token=private',
        3,
      );
      await tester.pump();
      expect(attempts, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(await result, [1, 2, 3]);
      expect(attempts, 2);
      expect(logs.first['round'], 4);
      expect(logs.first['httpStatus'], 503);
      expect(logs.last['event'], 'recovered');
      expect(jsonEncode(logs), isNot(contains('private')));
      client.close();
      debugPrint = originalPrint;
    },
  );

  testWidgets(
    'connection interruption stops after two attempts so UI can retry',
    (tester) async {
      captureLogs();
      var attempts = 0;
      final client = MockClient((_) async {
        attempts++;
        throw http.ClientException(
          'disconnected https://audio.example/private',
        );
      });
      final result = expectLater(
        downloadAudio(client, 'https://audio.example/test', 3),
        throwsA(
          isA<AudioPreparationFailure>().having(
            (e) => e.toString(),
            'message',
            '第4首试听下载失败，请重试',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await result;
      await tester.pump(const Duration(minutes: 2));
      expect(attempts, 2);
      expect(logs.where((e) => e['event'] == 'failed').length, 2);
      expect(jsonEncode(logs), isNot(contains('/private')));
      client.close();
      debugPrint = originalPrint;
    },
  );

  testWidgets('a stalled download times out and the retry completes', (
    tester,
  ) async {
    captureLogs();
    var attempts = 0;
    final stalled = Completer<http.Response>();
    final client = MockClient(
      (_) => ++attempts == 1
          ? stalled.future
          : Future.value(http.Response('ok', 200)),
    );
    final result = downloadAudio(client, 'https://audio.example/test', 4);
    await tester.pump();
    await tester.pump(const Duration(seconds: 40));
    await tester.pump(const Duration(seconds: 1));
    expect(utf8.decode(await result), 'ok');
    expect(logs.first['errorType'], 'TimeoutException');
    expect(attempts, 2);
    stalled.complete(http.Response('late', 200));
    client.close();
    debugPrint = originalPrint;
  });
}
