import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/models.dart';
import '../music/clip_analysis.dart';
import 'theme.dart';
import 'motion.dart';
import 'score_flight.dart';
import 'listening_stage.dart';
import '../screens/catalog.dart';

/// The stage and answer slots retain their size through lock-in and reveal.
class GameStage extends StatefulWidget {
  final int? clipSeconds;
  final VoidCallback? onReplayClip;
  final CatalogEntry entry;
  final Future<String?>? portrait;
  final List<String>? optionArtwork, optionArtists;
  final VoidCallback? onLeave;
  final bool online;
  final int index, streak, total;
  final double score;
  final RoundAward? award;
  final List<String> options;
  final int? selected, correct;
  final bool revealing, waiting, enabled;
  final double remaining;
  final String feedback, detail;
  final Track? track;
  final AudioClip? clip;
  final Stream<Duration> position;
  final ValueChanged<int> onAnswer;
  const GameStage({
    super.key,
    this.clipSeconds,
    this.onReplayClip,
    required this.entry,
    this.portrait,
    this.optionArtwork,
    this.optionArtists,
    this.onLeave,
    this.online = true,
    required this.index,
    this.total = 10,
    required this.score,
    this.award,
    required this.streak,
    required this.options,
    required this.selected,
    required this.correct,
    required this.revealing,
    required this.waiting,
    required this.enabled,
    required this.remaining,
    required this.feedback,
    required this.detail,
    required this.track,
    required this.clip,
    required this.position,
    required this.onAnswer,
  });

  @override
  State<GameStage> createState() => _GameStageState();
}

class _GameStageState extends State<GameStage> {
  Offset? origin;
  late double scoreFrom = widget.score;

  @override
  void didUpdateWidget(GameStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.score != oldWidget.score) {
      scoreFrom = math.min(oldWidget.score, widget.score);
    }
    if (widget.index != oldWidget.index ||
        (oldWidget.selected != null && widget.selected == null)) {
      origin = null;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;
      final stageHeight = largeText ? 200.0 : 168.0;
      final answerHeight = largeText ? 90.0 : 70.0;
      final openingSeconds = widget.remaining.ceil();
      final choice = widget.selected;
      final posterIndex = choice != null && choice >= 0
          ? choice
          : widget.revealing
          ? widget.correct
          : null;
      final revealedTrack = widget.revealing && posterIndex == widget.correct
          ? widget.track
          : null;
      return Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(13, 20, 13, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xff29222f),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xff483d4b)),
                      ),
                      child: MotionSwap.game(
                        child: Text(
                          '${widget.index + 1}',
                          key: ValueKey(widget.index),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '/ ${widget.total} 首',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xffc8becb),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey(widget.score),
                            tween: Tween(
                              begin: scoreFrom < widget.score ? 0 : 1,
                              end: 1,
                            ),
                            duration: RiffMotion.duration(
                              context,
                              const Duration(milliseconds: 680),
                            ),
                            builder: (_, t, _) {
                              final count = const Interval(
                                0,
                                430 / 680,
                                curve: RiffMotion.posterCurve,
                              ).transform(t);
                              final value =
                                  scoreFrom +
                                  (widget.score - scoreFrom) * count;
                              final grow = const Interval(
                                0,
                                .28,
                                curve: Curves.easeOutCubic,
                              ).transform(t);
                              final settle = const Interval(
                                .68,
                                1,
                                curve: Curves.easeInOut,
                              ).transform(t);
                              return Transform.scale(
                                alignment: Alignment.centerRight,
                                scale: 1 + .16 * grow * (1 - settle),
                                child: Text(
                                  value.toStringAsFixed(1),
                                  style: gameNumberType.copyWith(
                                    color: gold,
                                    fontSize: 28,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      ' 分',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    const SizedBox(width: 13),
                    if (!widget.online)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: StudioIcon(
                          StudioMark.wait,
                          size: 18,
                          color: gold,
                        ),
                      ),
                    if (widget.onLeave != null)
                      IconButton(
                        tooltip: '离开',
                        onPressed: widget.onLeave,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xff241c29),
                          side: const BorderSide(color: Color(0xff433847)),
                        ),
                        icon: const StudioIcon(
                          StudioMark.close,
                          size: 17,
                          color: paper,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 13),
                Row(
                  children: [
                    for (var n = 0; n < widget.total; n++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: RiffMotion.duration(context),
                          curve: RiffMotion.gameSpring,
                          height: 5,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: n < widget.index
                                ? const Color(0xffe0d7e2)
                                : n == widget.index
                                ? const Color(0xffaaa0ad)
                                : const Color(0xff392e3d),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                SizedBox(
                  height: stageHeight,
                  child: ListeningStage(
                    entry: widget.entry,
                    portrait: widget.portrait,
                    remaining: widget.remaining,
                    clipSeconds: widget.clipSeconds,
                    onReplay: widget.enabled ? widget.onReplayClip : null,
                    waiting: widget.waiting,
                    selected: choice,
                    revealing: widget.revealing,
                    correct:
                        widget.revealing && widget.selected == widget.correct,
                    song: posterIndex == null
                        ? null
                        : (
                            title: widget.options[posterIndex],
                            artist:
                                widget.optionArtists?[posterIndex] ??
                                revealedTrack?.artist,
                            artwork:
                                widget.optionArtwork?[posterIndex] ??
                                revealedTrack?.artwork,
                          ),
                    clip: widget.clip,
                    position: widget.position,
                  ),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < widget.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AnswerTile(
                      key: ValueKey('answer-$i'),
                      round: widget.index,
                      artwork: widget.optionArtwork?[i],
                      title: widget.options[i],
                      height: answerHeight,
                      selected: widget.selected == i,
                      correct: widget.revealing && widget.correct == i,
                      wrong:
                          widget.revealing &&
                          widget.selected == i &&
                          widget.correct != i,
                      onTapDown: (details) {
                        final box = context.findRenderObject() as RenderBox;
                        origin = box.globalToLocal(details.globalPosition);
                      },
                      enabled: widget.enabled,
                      onTap: () => widget.onAnswer(i),
                    ),
                  ),
                if (widget.clipSeconds != null)
                  TextButton(
                    onPressed: widget.enabled
                        ? () => widget.onAnswer(-1)
                        : null,
                    child: Text(widget.selected == -1 ? '已跳过' : '跳过这首'),
                  ),
              ],
            ),
          ),
          if (widget.index == 0 && widget.waiting)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: ink.withValues(alpha: .86),
                  child: Center(
                    child: Semantics(
                      liveRegion: true,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(openingSeconds),
                        tween: Tween(begin: 1.22, end: 1),
                        curve: RiffMotion.gameSpring,
                        duration: RiffMotion.duration(
                          context,
                          RiffMotion.gameSettle,
                        ),
                        builder: (_, scale, child) =>
                            Transform.scale(scale: scale, child: child),
                        child: Text(
                          '$openingSeconds',
                          semanticsLabel: '距离开场还有 $openingSeconds 秒',
                          style: gameNumberType.copyWith(
                            fontSize: 144,
                            height: 1,
                            color: gold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (widget.selected != null &&
              widget.feedback.isNotEmpty &&
              (!widget.revealing || widget.selected == widget.correct))
            Positioned.fill(
              child: IgnorePointer(
                child: ScoreFlight(
                  key: ValueKey((
                    widget.index,
                    widget.revealing,
                    widget.selected,
                  )),
                  origin:
                      origin ?? Offset(box.maxWidth / 2, box.maxHeight * .53),
                  revealed: widget.revealing,
                  success:
                      widget.revealing && widget.selected == widget.correct,
                  detail: widget.detail,
                  scoreLabel: widget.revealing ? widget.feedback : '已锁定',
                  combo: widget.revealing ? (widget.award?.combo ?? 0) : 0,
                  perfect: widget.revealing ? (widget.award?.perfect ?? 0) : 0,
                  streak: widget.streak,
                ),
              ),
            ),
        ],
      );
    },
  );
}

class AnswerTile extends StatefulWidget {
  final int round;
  final String title;
  final String? artwork;
  final GestureTapDownCallback onTapDown;
  final double height;
  final bool selected, correct, wrong, enabled;
  final VoidCallback onTap;
  const AnswerTile({
    super.key,
    required this.round,
    this.artwork,
    required this.title,
    required this.height,
    required this.selected,
    required this.correct,
    required this.wrong,
    required this.onTapDown,
    required this.enabled,
    required this.onTap,
  });
  @override
  State<AnswerTile> createState() => _AnswerTileState();
}

class _AnswerTileState extends State<AnswerTile>
    with SingleTickerProviderStateMixin {
  late final feedback = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  bool pressed = false;

  @override
  void didUpdateWidget(AnswerTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.round != oldWidget.round) feedback.reset();
    if ((widget.wrong && !oldWidget.wrong) ||
        (widget.selected &&
            widget.correct &&
            !(oldWidget.selected && oldWidget.correct))) {
      if (!MediaQuery.disableAnimationsOf(context)) feedback.forward(from: 0);
    }
  }

  @override
  void dispose() {
    feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final revealedAnswer = widget.correct && !widget.selected;
    final accent = revealedAnswer
        ? gold
        : widget.correct
        ? mint
        : widget.wrong
        ? pink
        : widget.selected
        ? gold
        : muted;
    final active = widget.selected || widget.correct;
    final mark = widget.correct
        ? StudioMark.ready
        : widget.wrong
        ? StudioMark.miss
        : StudioMark.lock;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: feedback,
      builder: (_, child) {
        final t = feedback.value;
        final dx = !reduced && widget.wrong
            ? math.sin(t * math.pi * 8) * 7 * (1 - t)
            : 0.0;
        final pulse = !reduced && widget.selected && widget.correct
            ? .035 * math.sin(math.pi * t) * (1 - t)
            : 0.0;
        return Transform.translate(
          offset: Offset(dx, 0),
          transformHitTests: false,
          child: Transform.scale(
            scale: 1 + pulse,
            transformHitTests: false,
            child: child,
          ),
        );
      },
      child: AnimatedScale(
        scale: pressed && !reduced ? .975 : 1,
        duration: RiffMotion.duration(
          context,
          const Duration(milliseconds: 320),
        ),
        curve: RiffMotion.gameSpring,
        child: Semantics(
          button: true,
          enabled: widget.enabled,
          selected: widget.selected,
          excludeSemantics: true,
          onTap: widget.enabled ? widget.onTap : null,
          label:
              '${widget.title}${widget.correct
                  ? '，正确答案'
                  : widget.wrong
                  ? '，回答错误'
                  : widget.selected
                  ? '，已锁定'
                  : ''}',
          child: Material(
            color: active
                ? Color.alphaBlend(
                    accent.withValues(alpha: .14),
                    const Color(0xff211a23),
                  )
                : const Color(0xff211a23),
            animationDuration: RiffMotion.duration(
              context,
              RiffMotion.posterSwap,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(23),
              side: BorderSide(
                width: 1,
                color: active ? accent : const Color(0xff392e3a),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTapDown: widget.enabled ? widget.onTapDown : null,
              onTap: widget.enabled ? widget.onTap : null,
              onHighlightChanged: (down) => setState(() => pressed = down),
              highlightColor: paper.withValues(alpha: .10),
              child: SizedBox(
                height: widget.height,
                child: Row(
                  children: [
                    const SizedBox(width: 11),
                    MotionSwap.game(
                      child: Artwork(
                        key: ValueKey((widget.round, widget.title)),
                        url: widget.artwork,
                        size: 50,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: MotionSwap.game(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.title,
                          key: ValueKey(widget.round),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 8),
                      TweenAnimationBuilder<double>(
                        key: ValueKey((
                          widget.round,
                          widget.correct,
                          widget.wrong,
                        )),
                        tween: Tween(begin: 0, end: 1),
                        duration: RiffMotion.duration(
                          context,
                          RiffMotion.posterSwap,
                        ),
                        curve: RiffMotion.posterCurve,
                        builder: (_, v, child) =>
                            Opacity(opacity: v, child: child),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StudioIcon(mark, size: 15, color: accent),
                            const SizedBox(width: 5),
                            Text(
                              revealedAnswer
                                  ? '正确答案'
                                  : widget.wrong
                                  ? '答错了'
                                  : widget.correct
                                  ? '答对了'
                                  : '已锁定',
                              style: TextStyle(
                                fontSize: 12,
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(width: 15),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RoundMemory {
  final Track? track;
  final String title;
  final RoundOutcome outcome;
  bool get correct => outcome == RoundOutcome.hit;
  final int elapsed;
  RoundMemory(Track this.track, this.outcome, this.elapsed)
    : title = track.title;
  RoundMemory.fromResult(RankedRound round, this.track)
    : title = round.title,
      outcome = round.outcome,
      elapsed = round.elapsed;
}

class FinishConfetti extends StatefulWidget {
  const FinishConfetti({super.key});
  @override
  State<FinishConfetti> createState() => _FinishConfettiState();
}

class _FinishConfettiState extends State<FinishConfetti>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context)) controller.forward();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: controller,
      builder: (_, _) => CustomPaint(
        painter: _ConfettiPainter(controller.value),
        size: Size.infinite,
      ),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  _ConfettiPainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    if (t == 0 || t == 1) return;
    final random = math.Random(27);
    for (var i = 0; i < 64; i++) {
      final x = random.nextDouble() * size.width;
      final drift = (random.nextDouble() - .5) * 140;
      final speed = .55 + random.nextDouble() * .65;
      canvas.save();
      canvas.translate(x + drift * t, -30 + (size.height + 80) * t * speed);
      canvas.rotate(t * (i.isEven ? 8 : -8));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-3, -5, 6, 11),
          const Radius.circular(1.5),
        ),
        Paint()
          ..color = [
            gold,
            pink,
            mint,
            violet,
            paper,
          ][i % 5].withValues(alpha: (1 - t).clamp(0, 1)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.t != t;
}

class RankMovement extends StatelessWidget {
  final int? before, after;
  final bool knownBefore;
  const RankMovement({
    super.key,
    required this.before,
    required this.after,
    required this.knownBefore,
  });
  @override
  Widget build(BuildContext context) {
    if (after == null) return const SizedBox.shrink();
    final delta = before == null ? 0 : before! - after!;
    final text = !knownBefore
        ? '当前最佳名次'
        : before == null
        ? '首次上榜'
        : delta > 0
        ? '上升 $delta 名'
        : delta < 0
        ? '下降 ${-delta} 名'
        : '稳住了，名次不变';
    return MotionEntrance.game(
      child: TweenAnimationBuilder<double>(
        tween: Tween(
          begin: (before ?? after!).toDouble(),
          end: after!.toDouble(),
        ),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, value, _) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: gold.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              StudioIcon(
                delta > 0
                    ? StudioMark.up
                    : delta < 0
                    ? StudioMark.down
                    : StudioMark.dash,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: gold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '#${value.round()}',
                style: const TextStyle(
                  color: gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 28,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
