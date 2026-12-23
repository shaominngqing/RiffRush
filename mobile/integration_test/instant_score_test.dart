import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/screens/game.dart';
import 'package:riffrush/widgets/game_stage.dart';
import 'package:riffrush/widgets/theme.dart';
import 'audio_recovery_test.dart'
    show RecoveryBackend, RecoveryState, UnavailableCacheDirectory, pumpUntil;

class DelayedAck extends RecoveryBackend {
  DelayedAck(super.prefs, super.urls);
  final ack = Completer<void>();
  final submissions = <Json>[];
  bool leaveOffline = false;
  @override
  int get now => 20000;
  @override
  GameSnapshot get snapshot => GameSnapshot.fromJson({
    'id': 'delayed',
    'host': uid,
    'code': '123456',
    'mode': 'classic',
    'classicVersion': 3,
    'phase': phase,
    'index': 1,
    'startsAt': 18766,
    'deadline': 28766,
    'serverNow': now,
    'persisted': false,
    'saveError': false,
    'entry': const CatalogEntry(
      id: 'test',
      kind: 'playlist',
      title: '即时判分',
    ).toJson(),
    'audio': urls.map((url) => {'url': url}).toList(),
    'players': [
      {
        'uid': uid,
        'nickname': '测试',
        'avatar': 0,
        'ready': true,
        'loaded': true,
        'answered': ack.isCompleted,
        'score': ack.isCompleted ? 1796.6 : 900,
        'streak': ack.isCompleted ? 2 : 1,
        'elapsed': ack.isCompleted ? 2334 : 1100,
        'choice': ack.isCompleted ? 1 : null,
        if (ack.isCompleted)
          'award': {'elapsed': 1234, 'base': 876.6, 'combo': 20, 'perfect': 0},
      },
    ],
    'question': {
      'source': 'itunes',
      'previewUrl': urls[1],
      'options': ['北', '南', '东', '西'],
      if (ack.isCompleted) 'answerKey': 1,
    },
  });
  @override
  Future<GameSnapshot> action(
    String id,
    String action, [
    Json body = const {},
  ]) async {
    if (action == 'leave' && leaveOffline) throw const ApiException('网络连接中断');
    if (action == 'loaded') phase = 'playing';
    if (action == 'answer') {
      submissions.add(body);
      if (submissions.length == 1) throw const ApiException('网络连接中断');
      await ack.future;
    }
    return snapshot;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('friend room locks the tap and scores on the personal receipt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // Resuming round two must succeed even if round one's audio is unavailable.
    final api = DelayedAck(prefs, [
      'asset:assets/melodies/missing-past-round.m4a',
      for (var i = 2; i <= 4; i++) 'asset:assets/melodies/$i.m4a',
    ]);
    final state = RecoveryState(prefs, api);
    final nativeProvider = PathProviderPlatform.instance;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: riffTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        GameScreen(state: state, initial: api.snapshot),
                  ),
                ),
                child: const Text('打开对局'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开对局'));
      await tester.pump();
      final clock = Stopwatch()..start();
      while (find.text('南').evaluate().isEmpty &&
          clock.elapsed < const Duration(seconds: 25)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('南'));
      await tester.pump();
      const tap = {'index': 1, 'choice': 1, 'elapsedMs': 1234};
      expect(api.submissions, [tap, tap]);
      expect(api.ack.isCompleted, isFalse);
      final before = tester.widget<GameStage>(find.byType(GameStage));
      expect(
        (
          before.selected,
          before.enabled,
          before.correct,
          before.score,
          before.feedback,
        ),
        (1, false, null, 900.0, '已锁定'),
      );
      // The optional answer cue reads the cache after the score is confirmed.
      final unavailable = UnavailableCacheDirectory();
      PathProviderPlatform.instance = unavailable;
      api.ack.complete();
      await pumpUntil(tester, () => unavailable.requests > 0);
      PathProviderPlatform.instance = nativeProvider;
      await tester.pump(const Duration(milliseconds: 450));
      final confirmed = tester.widget<GameStage>(find.byType(GameStage));
      expect(
        (
          confirmed.score,
          confirmed.streak,
          confirmed.feedback,
          confirmed.revealing,
        ),
        (1796.6, 2, '+896.6', true),
      );
      expect(find.byKey(const ValueKey('flight-1')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const ValueKey('flight-0')), findsNothing);
      for (final offline in [true, false]) {
        api.leaveOffline = offline;
        if (!offline) {
          await tester.tap(find.text('打开对局'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
        }
        await tester.tap(find.byTooltip('离开'));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.widgetWithText(FilledButton, '离开'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(state.activeGame, offline ? api.snapshot.id : null);
        expect(find.text('打开对局'), findsOneWidget);
      }
    } finally {
      PathProviderPlatform.instance = nativeProvider;
      if (!api.ack.isCompleted) api.ack.complete();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
      state.dispose();
    }
  });
}
