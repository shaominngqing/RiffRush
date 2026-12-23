@TestOn('vm')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/music/audio_cache_native.dart';
import 'package:riffrush/music/audio_log.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a local write failure identifies the cache and the affected song',
    () async {
      final temp = await Directory.systemTemp.createTemp('riffrush-test-');
      addTearDown(() => temp.delete(recursive: true));
      final blocker = await File('${temp.path}/file').create();
      final cache = AudioCache()..directory = Directory(blocker.path);
      addTearDown(cache.dispose);

      await expectLater(
        cache.load('asset:assets/melodies/1.m4a', 0, (_) async => 0),
        throwsA(
          isA<AudioPreparationFailure>().having(
            (e) => e.toString(),
            'message',
            '第1首无法保存试听缓存，请重试',
          ),
        ),
      );
    },
  );
}
