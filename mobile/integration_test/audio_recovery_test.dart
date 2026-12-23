import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:riffrush/data/app_state.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/music/session_playback.dart';
import 'package:riffrush/screens/game.dart';
import 'package:riffrush/widgets/game_stage.dart';
import 'package:riffrush/widgets/theme.dart';

class RecoveryBackend extends BackendClient {
  final List<String> urls;
  int index = 0, buffered = 0;
  String phase = 'loading';
  int? audioRevision;
  String? replacement;
  RecoveryBackend(super.prefs, this.urls) {
    uid = 'recovery-test';
  }
  GameSnapshot get snapshot => GameSnapshot.fromJson({
    'id': 'audio-recovery',
    'audioRevision': ?audioRevision,
    'host': uid,
    'phase': phase,
    'mode': 'snippet',
    'clipSeconds': 1,
    'index': index,
    'startsAt': now + 60000,
    'deadline': now + 180000,
    'serverNow': now,
    'persisted': false,
    'saveError': false,
    'entry': const CatalogEntry(
      id: 'test',
      kind: 'playlist',
      title: '恢复测试',
    ).toJson(),
    'audio': urls.map((url) => {'url': url}).toList(),
    'players': [
      {
        'uid': uid,
        'nickname': '测试',
        'avatar': 0,
        'ready': true,
        'loaded': buffered > index,
        'answered': false,
        'score': 0,
        'elapsed': 0,
      },
    ],
    'question': {
      'source': 'itunes',
      'previewUrl': urls[index],
      'options': ['A', 'B', 'C', 'D'],
    },
  });
  @override
  Future<GameSnapshot> game(String id) async => snapshot;
  @override
  Future<GameSnapshot> action(
    String id,
    String action, [
    Json body = const {},
  ]) async {
    if (action == 'replace-audio') {
      final i = body['index'] as int;
      if (body['url'] != urls[i]) {
        throw StateError('unexpected replacement URL');
      }
      urls[i] = replacement!;
      audioRevision = audioRevision! + 1;
    }
    if (action == 'loaded') {
      buffered = body['buffered'] as int;
      if (buffered > index) phase = 'playing';
    }
    return snapshot;
  }

  @override
  Future<Leaderboard> board(
    String period,
    String scope, {
    GameMode mode = GameMode.classic,
    int classicVersion = 3,
    int clipSeconds = 3,
    int offset = 0,
    int limit = 50,
  }) async => Leaderboard.fromJson({'entries': []});
  @override
  Future<WebSocketChannel> live(String gameId) async =>
      throw const ApiException('test uses polling');
}

class RecoveryState extends AppState {
  final RecoveryBackend api;
  RecoveryState(super.prefs, this.api);
  @override
  BackendClient get backend => api;
}

class UnavailableCacheDirectory extends PathProviderPlatform {
  int requests = 0;

  @override
  Future<String?> getTemporaryPath() async {
    requests++;
    throw ArgumentError('Cannot resolve native cache directory function');
  }
}

Future<void> pumpUntil(WidgetTester tester, bool Function() condition) async {
  final elapsed = Stopwatch()..start();
  while (!condition() && elapsed.elapsed < const Duration(seconds: 45)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(condition(), isTrue);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List fixture;
  setUpAll(() async {
    fixture = Uint8List.sublistView(
      await rootBundle.load('assets/melodies/1.m4a'),
    );
  });
  testWidgets(
    'opening cache lookup fails after HTTP 200 and retry opens the game',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final nativeProvider = PathProviderPlatform.instance;
      final unavailable = UnavailableCacheDirectory();
      var downloads = 0;
      server.listen((request) {
        downloads++;
        if (downloads == 1) PathProviderPlatform.instance = unavailable;
        request.response.add(fixture);
        request.response.close();
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final backend = RecoveryBackend(prefs, [
        'http://127.0.0.1:${server.port}/first.m4a',
        'asset:assets/melodies/2.m4a',
        'asset:assets/melodies/3.m4a',
      ]);
      final state = RecoveryState(prefs, backend);
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: riffTheme(),
            home: GameScreen(state: state, initial: backend.snapshot),
          ),
        );
        final message = find.textContaining('第1首无法保存试听缓存');
        await pumpUntil(tester, () => message.evaluate().isNotEmpty);
        expect(downloads, 1);
        expect(unavailable.requests, 1);
        expect(backend.buffered, 0);

        PathProviderPlatform.instance = nativeProvider;
        expect(find.text('重试'), findsNothing);
        await pumpUntil(tester, () => backend.buffered == 3);
        await pumpUntil(
          tester,
          () => find.byType(GameStage).evaluate().isNotEmpty,
        );
        expect(message, findsNothing);
        expect(downloads, 2);
        expect(tester.takeException(), isNull);
      } finally {
        PathProviderPlatform.instance = nativeProvider;
        await tester.pumpWidget(const SizedBox());
        state.dispose();
      }
    },
  );
  for (final recovery in ['playing', 'loading', 'foreground', 'replacement']) {
    testWidgets(
      'fourth download interruption recovers from $recovery without redownloading opening',
      (tester) async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final requests = List.filled(10, 0);
        var offline = true;
        server.listen((request) async {
          final index = int.parse(request.uri.path.substring(1));
          requests[index]++;
          if (index == 3 && offline || index == 4 && requests[index] == 1) {
            request.response.statusCode = 503;
          } else {
            request.response.add(fixture);
          }
          await request.response.close();
        });
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final backend = RecoveryBackend(
          prefs,
          List.generate(10, (i) => 'http://127.0.0.1:${server.port}/$i'),
        );
        if (recovery == 'replacement') {
          backend.audioRevision = 0;
          backend.replacement = 'asset:assets/melodies/4.m4a';
        }
        final state = RecoveryState(prefs, backend);
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: riffTheme(),
              home: GameScreen(state: state, initial: backend.snapshot),
            ),
          );
          if (recovery == 'replacement') {
            await pumpUntil(tester, () => backend.buffered == 10);
            expect(backend.audioRevision, 1);
            expect(requests, [1, 1, 1, 2, 2, 1, 1, 1, 1, 1]);
            expect(find.text('重试'), findsNothing);
            return;
          }
          final message = find.textContaining('第4首试听下载失败');
          await pumpUntil(tester, () => message.evaluate().isNotEmpty);
          expect(requests.take(4), [1, 1, 1, 2]);
          expect(backend.buffered, 3);
          if (recovery != 'playing') {
            backend.index = 3;
            backend.phase = 'loading';
            await pumpUntil(
              tester,
              () => find.byType(MaterialBanner).evaluate().isEmpty,
            );
            expect(message, findsOneWidget);
          }
          offline = false;
          if (recovery == 'foreground') {
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.paused,
            );
            tester.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.resumed,
            );
          } else {
            expect(find.text('重试'), findsNothing);
          }
          await pumpUntil(tester, () => backend.buffered == 10);
          await tester.pump(const Duration(seconds: 1));
          expect(requests, [1, 1, 1, 3, 2, 1, 1, 1, 1, 1]);
          expect(message, findsNothing);
          expect(find.text('重试'), findsNothing);
          expect(tester.takeException(), isNull);
          // ignore: avoid_print
          print(
            'RECOVERY PASS: $recovery; buffered=${backend.buffered}; requests=$requests',
          );
        } finally {
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
          state.dispose();
          await server.close(force: true);
        }
      },
    );
  }

  testWidgets(
    'a peer replaces an already cached clip and this phone loads the new URL',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final requests = <String, int>{};
      server.listen((r) {
        requests.update(r.uri.path, (n) => n + 1, ifAbsent: () => 1);
        r.response.add(fixture);
        r.response.close();
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final base = 'http://127.0.0.1:${server.port}';
      final backend = RecoveryBackend(
        prefs,
        List.generate(4, (i) => '$base/$i.m4a'),
      )..audioRevision = 0;
      final state = RecoveryState(prefs, backend);
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: riffTheme(),
            home: GameScreen(state: state, initial: backend.snapshot),
          ),
        );
        await pumpUntil(tester, () => backend.buffered == 4);
        backend.urls[3] = '$base/replacement.m4a';
        backend.audioRevision = 1;
        backend.buffered = 3;
        await pumpUntil(tester, () => backend.buffered == 4);
        expect(requests, {
          '/0.m4a': 1,
          '/1.m4a': 1,
          '/2.m4a': 1,
          '/3.m4a': 1,
          '/replacement.m4a': 1,
        });
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        state.dispose();
        await server.close(force: true);
      }
    },
  );

  testWidgets(
    'ten real iTunes AAC previews play to completion',
    (tester) async {
      final response = await http
          .get(
            Uri.https('itunes.apple.com', '/search', {
              'term': '陈奕迅',
              'country': 'HK',
              'entity': 'song',
              'limit': '15',
            }),
          )
          .timeout(const Duration(seconds: 25));
      expect(response.statusCode, 200);
      final tracks = ((jsonDecode(response.body) as Json)['results'] as List)
          .where((t) => t['previewUrl'] != null)
          .take(10)
          .toList();
      expect(tracks.length, 10);
      final playback = SessionPlayback();
      try {
        await playback.player.setVolume(0);
        final opening = Completer<void>();
        final preparation = playback.prepareAll(
          tracks.map((t) => t['previewUrl'] as String).toList(),
          (count) async {
            if (count == 3) opening.complete();
          },
        );
        unawaited(
          preparation.catchError((Object e, StackTrace stack) {
            if (!opening.isCompleted) opening.completeError(e, stack);
          }),
        );
        await opening.future;
        for (var index = 0; index < 10; index++) {
          if (playback.clips.length <= index) await preparation;
          await playback.select(index);
          await playback
              .play(Duration.zero)
              .timeout(const Duration(seconds: 20));
          expect(
            playback.player.position.inMilliseconds,
            greaterThanOrEqualTo(9500),
          );
          // ignore: avoid_print
          print(
            'ITUNES ROUND ${index + 1}: ${tracks[index]['trackName']}; played=${playback.player.position.inMilliseconds}ms',
          );
        }
        await preparation;
      } finally {
        await playback.dispose();
      }
    },
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
