import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;
import 'clip_analysis.dart';
import 'audio_download.dart';
import 'audio_log.dart';

class AudioCache {
  http.Client client = http.Client();
  void cancelDownload() {
    client.close();
    client = http.Client();
  }

  final context = web.AudioContext();
  final urls = <String>[];
  Future<AudioClip> load(
    String url,
    int index,
    Future<int> Function(List<double>) selectStart,
  ) async {
    final bytes = await downloadAudio(client, url, index);
    final elapsed = Stopwatch()..start();
    var stage = 'decode';
    try {
      final audio = await context
          .decodeAudioData(Uint8List.fromList(bytes).buffer.toJS)
          .toDart
          .timeout(const Duration(seconds: 30));
      stage = 'waveform';
      elapsed.reset();
      final channels = List.generate(
        audio.numberOfChannels,
        (i) => audio.getChannelData(i).toDart,
      );
      final step = (audio.sampleRate / 20).round();
      final peaks = List.generate(audio.length ~/ step, (i) {
        var peak = 0.0;
        for (final samples in channels) {
          for (var n = i * step; n < (i + 1) * step; n++) {
            peak = math.max(peak, samples[n].abs());
          }
        }
        return peak;
      });
      stage = 'clip_start';
      final start = await selectStart(peaks);
      final resource = web.URL.createObjectURL(
        web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'audio/mp4')),
      );
      urls.add(resource);
      return AudioClip(Uri.parse(resource), peaks, start);
    } on AudioPreparationFailure {
      rethrow;
    } catch (error, stack) {
      audioLog(
        'failed',
        stage: stage,
        index: index,
        url: url,
        elapsedMs: elapsed.elapsedMilliseconds,
        error: error,
        stack: stack,
      );
      throw AudioPreparationFailure(index, stage);
    }
  }

  Future<void> dispose() async {
    client.close();
    for (final url in urls) {
      web.URL.revokeObjectURL(url);
    }
    await context.close().toDart;
  }
}
