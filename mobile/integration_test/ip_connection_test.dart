// Run in the isolated probe app with adb reverse removed. This creates one
// labelled test guest and completes a real ten-track, ten-second snippet game.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:riffrush/data/backend.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/music/catalog.dart';
import 'package:riffrush/music/session_playback.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'direct HTTPS IP, WSS and ten real iTunes clips',
    (tester) async {
      final endpoint = Uri.parse(BackendClient.baseUrl);
      expect(endpoint.scheme, 'https');
      expect(InternetAddress.tryParse(endpoint.host), isNotNull);
      // This test is installed under app.riffrush.audio_probe, never the game.
      await const FlutterSecureStorage().delete(key: 'riffrush_player_session');
      final backend = BackendClient(await SharedPreferences.getInstance());
      final playback = SessionPlayback();
      addTearDown(() async {
        await playback.dispose();
        backend.close();
      });
      final health = await backend.request('GET', '/health', auth: false);
      expect(health['ok'], true);
      final profile = await backend.profile();
      expect(profile.uid, isNotEmpty);
      final suffix = DateTime.now().millisecondsSinceEpoch.toString().substring(
        7,
      );
      await backend.updateProfile('IP验证$suffix', 0);
      final catalog = ITunesCatalog(backend);
      final entries = await catalog.search(
        '陈奕迅',
        'artist',
        'HK',
        includeArtwork: false,
      );
      expect(entries, isNotEmpty);
      final entry = entries.first;
      var game = await backend.create(
        entry,
        false,
        mode: GameMode.snippet,
        clipSeconds: 10,
      );
      expect(game.audio, hasLength(10));
      final live = await backend.live(game.id);
      final phases = <String>{};
      final firstSnapshot = Completer<void>();
      final subscription = live.stream.listen((raw) {
        final snapshot = jsonDecode(raw as String) as Json;
        phases.add(snapshot['phase'] as String);
        if (!firstSnapshot.isCompleted) firstSnapshot.complete();
      });
      addTearDown(() async {
        await subscription.cancel();
        await live.sink.close();
      });
      await firstSnapshot.future.timeout(const Duration(seconds: 15));
      // ignore: avoid_print
      print('IP PASS: HTTPS certificate, guest, search, create, WSS');
      await playback.prepareAll(game.audio, (count) async {
        // ignore: avoid_print
        print('IP AUDIO: cached $count/10');
      });
      game = await backend.action(game.id, 'loaded', {
        'index': 0,
        'buffered': 10,
        'audioRevision': ?game.audioRevision,
      });
      await playback.player.setVolume(0);
      for (var i = 0; i < 10; i++) {
        expect(game.phase, 'playing');
        expect(game.index, i);
        await Future<void>.delayed(
          Duration(milliseconds: max(0, game.startsAt - backend.now)),
        );
        await playback.select(i);
        await playback.play(Duration.zero).timeout(const Duration(seconds: 15));
        expect(
          playback.player.position.inMilliseconds,
          greaterThanOrEqualTo(9500),
        );
        // Skip intentionally: the connectivity probe should not earn high scores.
        game = await backend.action(game.id, 'answer', {
          'index': i,
          'choice': -1,
          'url': game.audio[i],
        });
        expect(game.phase, 'reveal');
        await Future<void>.delayed(
          Duration(milliseconds: max(0, game.deadline - backend.now) + 400),
        );
        game = await backend.game(game.id);
        // ignore: avoid_print
        print('IP ROUND PASS: ${i + 1}/10 (10 seconds played)');
      }
      expect(game.phase, 'finished');
      game = await backend.action(game.id, 'save');
      expect(game.persisted, true);
      expect(phases, containsAll(['loading', 'playing', 'reveal', 'finished']));
      // ignore: avoid_print
      print(
        'IP DIRECT PASS: ten real tracks, ten rounds, WSS, saved result; ${BackendClient.baseUrl}',
      );
    },
    timeout: const Timeout(Duration(minutes: 12)),
  );
}
