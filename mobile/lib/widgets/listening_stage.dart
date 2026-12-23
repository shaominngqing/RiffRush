import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/models.dart';
import '../music/clip_analysis.dart';
import '../screens/catalog.dart';
import 'motion.dart';
import 'poster_backdrop.dart';
import 'theme.dart';

class ListeningStage extends StatelessWidget {
  final CatalogEntry entry;
  final Future<String?>? portrait;
  final int? clipSeconds;
  final VoidCallback? onReplay;
  final bool waiting, revealing, correct;
  final int? selected;
  final double remaining;
  final ({String title, String? artist, String? artwork})? song;
  final AudioClip? clip;
  final Stream<Duration> position;

  const ListeningStage({
    super.key,
    required this.entry,
    this.portrait,
    this.clipSeconds,
    this.onReplay,
    required this.waiting,
    required this.selected,
    required this.revealing,
    required this.correct,
    required this.remaining,
    required this.song,
    required this.clip,
    required this.position,
  });

  @override
  Widget build(BuildContext context) {
    final album = entry.kind == 'album';
    final artist = entry.kind == 'artist';
    final locked = selected != null;
    final skipped = selected == -1;
    final timeout = revealing && !locked && clipSeconds == null;
    final seconds = remaining.ceil().clamp(0, 10);
    final poster = song;
    final (mark, status) = switch ((revealing, correct, skipped, timeout)) {
      (false, _, _, _) => (StudioMark.lock, '等待揭晓'),
      (_, true, _, _) => (StudioMark.ready, '答对了'),
      (_, _, true, _) => (StudioMark.wait, '已跳过'),
      (_, _, _, true) => (StudioMark.wait, '超时未答 · 0 分'),
      _ => (StudioMark.miss, '答错了'),
    };
    final subtitle = poster?.artist?.isNotEmpty == true
        ? poster!.artist!
        : skipped
        ? '已跳过'
        : timeout
        ? '超时未答'
        : '你选的歌';
    final motion = RiffMotion.duration(context, RiffMotion.posterSwap);
    return ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (artist)
            FutureBuilder<String?>(
              future: portrait,
              builder: (_, photo) {
                final url = photo.data ?? entry.artwork;
                return PosterPalette(
                  url: url,
                  builder: (edge) => PosterBackdrop(
                    url: url,
                    style: PosterStyle.artist,
                    edgeColor: edge,
                  ),
                );
              },
            )
          else
            PosterPalette(
              url: entry.artwork,
              builder: (edge) {
                final shade = Color.lerp(edge, Colors.black, .64)!;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: Color.lerp(edge, Colors.black, .35)!),
                    if (!album && entry.artwork?.isNotEmpty == true)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FractionallySizedBox(
                          widthFactor: .79,
                          heightFactor: 1,
                          child: Image(
                            image: catalogImage(entry.artwork!),
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            shade,
                            shade.withAlpha(245),
                            shade.withAlpha(128),
                            shade.withAlpha(0),
                          ],
                          stops: [0, .29, .52, .85],
                        ),
                      ),
                    ),
                    if (album)
                      Positioned(
                        right: 50,
                        top: 12,
                        bottom: 12,
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: FittedBox(
                              fit: BoxFit.cover,
                              child: Artwork(url: entry.artwork, size: 128),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          AnimatedSwitcher(
            duration: motion,
            reverseDuration: motion,
            layoutBuilder: (current, old) => Stack(
              fit: StackFit.expand,
              children: [
                for (final item in [...old, ?current])
                  IgnorePointer(
                    key: item.key,
                    ignoring: item != current,
                    child: ExcludeSemantics(
                      excluding: item != current,
                      child: item,
                    ),
                  ),
              ],
            ),
            transitionBuilder: (child, progress) =>
                FadeTransition(opacity: progress, child: child),
            switchInCurve: RiffMotion.posterCurve,
            switchOutCurve: RiffMotion.posterCurve.flipped,
            child: poster == null
                ? Stack(
                    key: const ValueKey('prompt'),
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        left: 17,
                        right: 60,
                        bottom: 18,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListeningSignal(
                              clip: clip,
                              position: position,
                              active: !waiting && !locked && !revealing,
                            ),
                            const SizedBox(height: 5),
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 31,
                                height: 1.16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              waiting
                                  ? '准备听歌'
                                  : skipped
                                  ? '已跳过'
                                  : clipSeconds == null
                                  ? '正在播放哪首歌？'
                                  : '$clipSeconds 秒片段 · 不限时，可重播',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 11,
                        top: 11,
                        child: Semantics(
                          label: !locked && !waiting && clipSeconds == null
                              ? '还剩 $seconds 秒'
                              : null,
                          child: SizedBox.square(
                            dimension: clipSeconds != null ? 44 : 33,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xd917131c),
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Positioned.fill(
                                    child: CircularProgressIndicator(
                                      value:
                                          revealing ||
                                              clipSeconds != null ||
                                              waiting
                                          ? 1
                                          : (remaining / 10).clamp(0, 1),
                                      color: paper,
                                      backgroundColor: const Color(0xff6a636f),
                                      strokeWidth: 1.6,
                                      strokeAlign: CircularProgressIndicator
                                          .strokeAlignInside,
                                      strokeCap: StrokeCap.round,
                                    ),
                                  ),
                                  if (revealing || locked || waiting)
                                    StudioIcon(
                                      revealing
                                          ? (correct
                                                ? StudioMark.ready
                                                : timeout
                                                ? StudioMark.wait
                                                : StudioMark.miss)
                                          : locked
                                          ? StudioMark.lock
                                          : StudioMark.wait,
                                      size: 20,
                                      color: paper,
                                    )
                                  else if (clipSeconds != null)
                                    IconButton(
                                      tooltip: '重播片段',
                                      onPressed: onReplay,
                                      icon: const StudioIcon(
                                        StudioMark.replay,
                                        size: 22,
                                      ),
                                    )
                                  else
                                    ExcludeSemantics(
                                      child: Text(
                                        '$seconds',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : PosterPalette(
                    key: ValueKey(poster.title),
                    url: poster.artwork,
                    builder: (edge) {
                      final foreground = edge.computeLuminance() > .179
                          ? Colors.black
                          : Colors.white;
                      return TweenAnimationBuilder<double>(
                        duration: motion,
                        curve: RiffMotion.posterCurve,
                        tween: Tween(begin: 0, end: 1),
                        builder: (_, t, copy) => Stack(
                          fit: StackFit.expand,
                          children: [
                            Transform.scale(
                              scale: 1 + .018 * (1 - t),
                              child: PosterBackdrop(
                                url: poster.artwork,
                                style: PosterStyle.song,
                                edgeColor: edge,
                              ),
                            ),
                            Positioned(
                              left: 17,
                              right: 8,
                              bottom: 18,
                              child: FractionallySizedBox(
                                widthFactor: .50,
                                alignment: Alignment.centerLeft,
                                child: Transform.translate(
                                  offset: Offset(0, (1 - t) * 7),
                                  child: copy,
                                ),
                              ),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              label: status,
                              child: Container(
                                width: 21,
                                height: 21,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: mark == StudioMark.miss
                                      ? const Color(0xff82334b)
                                      : const Color(0xff265852),
                                ),
                                child: StudioIcon(
                                  mark,
                                  size: 12,
                                  color: const Color(0xffdffff3),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              poster.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 31,
                                height: 1.16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.1,
                                color: foreground,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                                color: foreground,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                border: Border.all(color: const Color(0x2bffffff)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ListeningSignal extends StatelessWidget {
  final AudioClip? clip;
  final Stream<Duration> position;
  final bool active;
  const ListeningSignal({
    super.key,
    required this.clip,
    required this.position,
    required this.active,
  });
  @override
  Widget build(BuildContext context) {
    final peaks = clip?.peaks ?? const <double>[];
    final listen =
        active && !MediaQuery.disableAnimationsOf(context) && peaks.isNotEmpty;
    return StreamBuilder<Duration>(
      stream: listen ? position : null,
      builder: (_, value) {
        final index =
            ((clip?.startMs ?? 0) + (value.data?.inMilliseconds ?? 0)) ~/ 50;
        return SizedBox(
          width: 35,
          height: 19,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 7; i++)
                Container(
                  width: 3,
                  height: listen
                      ? 3 +
                            15 *
                                math.sqrt(
                                  peaks[(index + i * 2) % peaks.length].clamp(
                                    0,
                                    1,
                                  ),
                                )
                      : const [6.0, 12.0, 9.0, 18.0, 11.0, 15.0, 7.0][i],
                  decoration: BoxDecoration(
                    color: paper,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
