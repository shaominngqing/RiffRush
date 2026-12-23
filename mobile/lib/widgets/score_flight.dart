import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'theme.dart';

/// A reveal lives in the stage's foreground so it can fly across answer slots.
class ScoreFlight extends StatelessWidget {
  final Offset origin;
  final bool revealed, success;
  final String scoreLabel, detail;
  final int combo, perfect, streak;
  const ScoreFlight({
    super.key,
    required this.origin,
    required this.revealed,
    required this.success,
    required this.scoreLabel,
    required this.detail,
    required this.combo,
    required this.perfect,
    required this.streak,
  });

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final color = !revealed
        ? paper
        : success
        ? mint
        : pink;
    final labels = [
      (scoreLabel, color, revealed ? 36.0 : 16.0, 0.0),
      if (combo > 0) ('$streak 连击  +$combo', gold, 20.0, .14),
      if (perfect > 0) ('十题全对  +$perfect', gold, 22.0, .29),
    ];
    return Semantics(
      liveRegion: true,
      label: [...labels.map((l) => l.$1), detail].join('，'),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (_, bounds) {
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: revealed ? 1850 : 620),
              builder: (_, t, _) {
                if (t == 1) return const SizedBox.shrink();
                return Stack(
                  children: [
                    if (!reduced && t < .48)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _Burst(
                            origin,
                            t / .48,
                            color,
                            revealed && success,
                          ),
                        ),
                      ),
                    for (var i = 0; i < labels.length; i++)
                      if (t >= labels[i].$4)
                        Builder(
                          builder: (_) {
                            final (label, tint, fontSize, delay) = labels[i];
                            final u = ((t - delay) / (1 - delay)).clamp(
                              0.0,
                              1.0,
                            );
                            final enter = (u / .17).clamp(0.0, 1.0);
                            final rise = Curves.easeOutQuad.transform(u);
                            final travel = !revealed ? 48.0 : 158.0 - 45 * i;
                            final width = math.min(
                              bounds.maxWidth - 8,
                              (i == 0 ? 158.0 : 180.0) *
                                  MediaQuery.textScalerOf(context).scale(1),
                            );
                            final height = fontSize * 1.3;
                            final direction = origin.dx < bounds.maxWidth / 2
                                ? 1
                                : -1;
                            final endX =
                                (origin.dx + direction * (i.isEven ? 24 : 53))
                                    .clamp(
                                      width / 2 + 4,
                                      bounds.maxWidth - width / 2 - 4,
                                    );
                            // Start every label at the finger; drift inwards for edge taps.
                            final x = reduced
                                ? endX
                                : origin.dx +
                                      (endX - origin.dx) *
                                          Curves.easeOut.transform(enter);
                            final y = reduced
                                ? (origin.dy -
                                          113 +
                                          (i > 0 ? 54 : 0) +
                                          (i == 2 ? 34 : 0))
                                      .clamp(0.0, bounds.maxHeight - height)
                                : math.max(
                                    4.0 + i * 28,
                                    origin.dy - height / 2 - 8 - rise * travel,
                                  );
                            final scale = reduced
                                ? 1.0
                                : .42 +
                                      .58 * Curves.elasticOut.transform(enter);
                            final alpha = (1 - (u - .55) / .45).clamp(0.0, 1.0);
                            final style =
                                (i == 0 && revealed
                                        ? gameNumberType
                                        : const TextStyle())
                                    .copyWith(
                                      fontWeight: FontWeight.w900,
                                      height: 1.05,
                                      fontSize: fontSize,
                                      color: tint,
                                      shadows: const [
                                        Shadow(
                                          color: ink,
                                          offset: Offset(0, 2),
                                          blurRadius: 3,
                                        ),
                                      ],
                                    );
                            return Positioned(
                              left: x - width / 2,
                              top: y,
                              width: width,
                              height: height,
                              child: Opacity(
                                opacity: alpha,
                                child: Transform.scale(
                                  scale: scale,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Transform.rotate(
                                      angle: reduced
                                          ? 0
                                          : (i == 0 ? -.055 : .035),
                                      child: Stack(
                                        children: [
                                          Text(
                                            label,
                                            style: style.copyWith(
                                              foreground: Paint()
                                                ..style = PaintingStyle.stroke
                                                ..strokeJoin = StrokeJoin.round
                                                ..strokeWidth = 4
                                                ..color = ink,
                                            ),
                                          ),
                                          Text(
                                            label,
                                            key: ValueKey('flight-$i'),
                                            style: style,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Burst extends CustomPainter {
  final Offset origin;
  final double t;
  final Color color;
  final bool bubbles;
  _Burst(this.origin, this.t, this.color, this.bubbles);

  @override
  void paint(Canvas canvas, Size size) {
    final progress = Curves.easeOutCubic.transform(t);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 * (1 - t) + .5
      ..color = color.withValues(alpha: (1 - t) * .88);
    canvas.drawCircle(origin, 4 + progress * (bubbles ? 30 : 16), brush);
    if (!bubbles) return;
    for (var i = 0; i < 7; i++) {
      final angle = -math.pi * (.05 + i * .15);
      final distance = 7 + progress * (i.isEven ? 53 : 40);
      final center =
          origin +
          Offset(
            math.cos(angle) * distance,
            math.sin(angle) * distance - 13 * t,
          );
      canvas.drawCircle(center, (i.isEven ? 4 : 2.5) * (1 - .65 * t), brush);
    }
  }

  @override
  bool shouldRepaint(_Burst old) =>
      old.t != t ||
      old.origin != origin ||
      old.color != color ||
      old.bubbles != bubbles;
}
