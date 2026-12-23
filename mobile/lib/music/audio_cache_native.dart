import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:just_waveform/just_waveform.dart';
import 'package:path_provider/path_provider.dart';
import 'clip_analysis.dart';
import 'audio_download.dart';
import 'audio_log.dart';

class AudioCache {
  http.Client client = http.Client();
  void cancelDownload() {
    client.close();
    client = http.Client();
  }

  Directory? directory;
  Future<AudioClip> load(
    String url,
    int index,
    Future<int> Function(List<double>) selectStart,
  ) async {
    final bytes = await downloadAudio(client, url, index);
    final elapsed = Stopwatch()..start();
    var stage = 'cache_write';
    try {
      directory ??= await (await getTemporaryDirectory()).createTemp(
        'riffrush-',
      );
      // AVPlayer uses the local extension when opening the cached recording.
      final extension =
          RegExp(
            r'\.(wav|mp3|aac|mp4|m4a)$',
          ).firstMatch(Uri.parse(url).path.toLowerCase())?.group(1) ??
          'm4a';
      final file = File('${directory!.path}/$index.$extension');
      await file.writeAsBytes(bytes);
      stage = 'decode';
      elapsed.reset();
      final result = await JustWaveform.extract(
        audioInFile: file,
        waveOutFile: File('${file.path}.wave'),
        zoom: const WaveformZoom.pixelsPerSecond(20),
      ).last.timeout(const Duration(seconds: 30));
      stage = 'waveform';
      elapsed.reset();
      final wave = result.waveform!;
      final scale = wave.flags & 1 == 0 ? 32768.0 : 128.0;
      // just_waveform 0.0.7 uses a 10-byte offset for 16-bit data; the v1 header
      // is 20 bytes. Read the file payload explicitly so header bytes never
      // become fake audio peaks or shift the detected onset.
      final data = ByteData.sublistView(
        await File('${file.path}.wave').readAsBytes(),
      );
      final sampleBytes = wave.flags & 1 == 0 ? 2 : 1;
      if (data.lengthInBytes < 20 + wave.length * 2 * sampleBytes) {
        throw StateError('音频波形不完整，请重试');
      }
      // Resample to exactly 20 Hz, independent of the codec sample rate.
      final peaks = List.generate(wave.duration.inMilliseconds ~/ 50, (i) {
        final pixel = wave
            .positionToPixel(Duration(milliseconds: i * 50))
            .floor();
        final offset = 20 + pixel * 2 * sampleBytes;
        final low = sampleBytes == 2
            ? data.getInt16(offset, Endian.little)
            : data.getInt8(offset);
        final high = sampleBytes == 2
            ? data.getInt16(offset + 2, Endian.little)
            : data.getInt8(offset + 1);
        return math.max(low.abs(), high.abs()) / scale;
      });
      stage = 'clip_start';
      return AudioClip(file.uri, peaks, await selectStart(peaks));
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
    if (directory != null && await directory!.exists()) {
      await directory!.delete(recursive: true);
    }
  }
}
