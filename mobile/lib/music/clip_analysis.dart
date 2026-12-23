import 'dart:math' as math;

/// Peak envelope from decoded samples, at 20 bins/second. No synthetic bars.
class AudioClip {
  final Uri uri;
  final List<double> peaks;
  final int startMs;
  const AudioClip(this.uri, this.peaks, this.startMs);
}

int audibleStart(List<double> peaks) {
  if (peaks.length < 200) throw StateError('试听不足十秒，请换个专场');
  final peak = peaks.reduce(math.max);
  if (peak < .003) throw StateError('这段试听几乎没有声音，请重新选曲');
  final threshold = math.max(.008, peak * .06);
  var best = 0, bestQuiet = double.infinity;
  for (var start = 0; start <= peaks.length - 200; start++) {
    // Require an audible onset sustained for 300 ms, not just a click.
    if (peaks.skip(start).take(6).where((p) => p >= threshold).length < 5) {
      continue;
    }
    final quiet = peaks
        .skip(start)
        .take(200)
        .where((p) => p < threshold)
        .length
        .toDouble();
    if (quiet < bestQuiet) {
      bestQuiet = quiet;
      best = start;
    }
    if (quiet <= 4) break;
  }
  return best * 50;
}

/// Pick a continuous window for this question, using the requested playback length.
int randomAudibleStart(List<double> peaks, int seconds, int seed) {
  final width = seconds * 20;
  if (peaks.length < width) throw StateError('试听不足 $seconds 秒，请换个专场');
  final threshold = math.max(.008, peaks.reduce(math.max) * .06);
  final voiced = List<int>.filled(peaks.length + 1, 0);
  for (var i = 0; i < peaks.length; i++) {
    voiced[i + 1] = voiced[i] + (peaks[i] >= threshold ? 1 : 0);
  }

  final windows = <({int start, int audible})>[];
  var best = 0;
  var hasClearOnset = false;
  for (var start = 0; start + width <= peaks.length; start++) {
    final audible = voiced[start + width] - voiced[start];
    if (audible < 5) continue;
    final clearOnset =
        peaks[start] >= threshold && voiced[start + 6] - voiced[start] >= 5;
    if (clearOnset && !hasClearOnset) {
      hasClearOnset = true;
      windows.clear();
      best = 0;
    }
    if (hasClearOnset && !clearOnset) continue;
    windows.add((start: start, audible: audible));
    best = math.max(best, audible);
  }
  if (windows.isEmpty) throw StateError('这段试听几乎没有声音，请重新选曲');
  // Keep passages within 5% of the best audible coverage, even in a quiet song.
  final minimum = best - best ~/ 20;
  final candidates = windows.where((w) => w.audible >= minimum).toList();
  return candidates[math.Random(seed).nextInt(candidates.length)].start * 50;
}
