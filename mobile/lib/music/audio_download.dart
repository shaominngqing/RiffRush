import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'audio_log.dart';

/// Retry a brief network interruption once; a longer outage returns to the UI.
Future<Uint8List> downloadAudio(
  http.Client client,
  String url,
  int index,
) async {
  if (url.startsWith('asset:assets/melodies/')) {
    final data = await rootBundle.load(url.substring(6));
    return Uint8List.sublistView(data);
  }
  for (var attempt = 1; ; attempt++) {
    final elapsed = Stopwatch()..start();
    int? status;
    try {
      final response = await client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 40));
      status = response.statusCode;
      if (status != 200) throw StateError('试听下载失败（HTTP $status）');
      if (attempt > 1) {
        audioLog(
          'recovered',
          stage: 'download',
          index: index,
          url: url,
          attempt: attempt,
          elapsedMs: elapsed.elapsedMilliseconds,
          status: status,
        );
      }
      return response.bodyBytes;
    } catch (error, stack) {
      audioLog(
        'failed',
        stage: 'download',
        index: index,
        url: url,
        attempt: attempt,
        elapsedMs: elapsed.elapsedMilliseconds,
        status: status,
        error: error,
        stack: stack,
      );
      if (attempt == 2) throw AudioPreparationFailure(index, 'download');
      audioLog('retry', stage: 'download', index: index, url: url, attempt: 2);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}
