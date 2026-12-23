import 'dart:convert';
import 'package:flutter/foundation.dart';

class AudioPreparationFailure implements Exception {
  const AudioPreparationFailure(this.index, this.stage);
  final int index;
  final String stage;

  @override
  String toString() {
    final reason = switch (stage) {
      'download' => '试听下载失败',
      'cache_write' => '无法保存试听缓存',
      'decode' || 'waveform' => '无法读取试听音频',
      _ => '音乐准备中断',
    };
    return '第${index + 1}首$reason，请重试';
  }
}

/// Device logs only: no credentials, complete media URLs or automatic uploads.
void audioLog(
  String event, {
  required String stage,
  int? index,
  String? url,
  String? gameId,
  int? buffered,
  int? attempt,
  int? elapsedMs,
  int? status,
  Object? error,
  StackTrace? stack,
}) {
  debugPrint(
    '[RiffRush audio] ${jsonEncode({
      'time': DateTime.now().toUtc().toIso8601String(),
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'event': event,
      'stage': stage,
      if (index != null) 'round': index + 1,
      if (url != null) 'host': Uri.parse(url).host,
      'game': ?gameId,
      'buffered': ?buffered,
      'attempt': ?attempt,
      'elapsedMs': ?elapsedMs,
      'httpStatus': ?status,
      if (error != null) ...{'errorType': error.runtimeType.toString(), 'error': error.toString().replaceAll(RegExp(r'https?://\S+'), '<media-url>')},
      if (stack != null) 'stack': stack.toString().split('\n').take(4).join('\n'),
    })}',
  );
}
