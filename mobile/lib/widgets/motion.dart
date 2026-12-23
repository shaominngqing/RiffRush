import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

abstract final class RiffMotion {
  static const Curve ease = Cubic(0.22, 1.0, 0.36, 1.0);
  static final Curve gameSpring = _SpringCurve();
  static const Curve snappy = Cubic(0.25, 0.1, 0.25, 1.0);
  static final Curve progress = _SpringCurve(damping: 30);
  static const posterCurve = Cubic(1 / 3, 1, 2 / 3, 1);
  static const posterSwap = Duration(milliseconds: 380);
  static const gameSettle = Duration(milliseconds: 520);
  static const settle = Duration(milliseconds: 280);
  static const quick = Duration(milliseconds: 160);
  static Duration duration(BuildContext context, [Duration value = settle]) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
}

class _SpringCurve extends Curve {
  final SpringSimulation simulation;
  _SpringCurve({double damping = 23})
    : simulation = SpringSimulation(
        SpringDescription(mass: 1, stiffness: 220, damping: damping),
        0,
        1,
        0,
      );
  @override
  double transformInternal(double t) =>
      simulation.x(t * .65) / simulation.x(.65);
}

class MotionSwap extends StatelessWidget {
  final Widget child;
  final bool resize;
  final bool _game;
  final AlignmentGeometry alignment;
  const MotionSwap({super.key, required this.child, this.resize = false})
    : _game = false,
      alignment = Alignment.center;
  const MotionSwap.game({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
    this.resize = false,
  }) : _game = true;
  @override
  Widget build(BuildContext context) {
    final swap = AnimatedSwitcher(
      duration: RiffMotion.duration(
        context,
        _game ? RiffMotion.gameSettle : const Duration(milliseconds: 220),
      ),
      reverseDuration: RiffMotion.duration(
        context,
        _game ? const Duration(milliseconds: 180) : RiffMotion.quick,
      ),
      switchInCurve: _game ? Curves.linear : RiffMotion.ease,
      switchOutCurve: _game ? Curves.linear : Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        children: [
          for (final item in [...previous, ?current])
            IgnorePointer(
              key: item.key,
              ignoring: item != current,
              child: ExcludeSemantics(excluding: item != current, child: item),
            ),
        ],
      ),
      transitionBuilder: _game
          ? _gameTransition
          : AnimatedSwitcher.defaultTransitionBuilder,
      child: child,
    );
    return resize
        ? AnimatedSize(
            duration: RiffMotion.duration(
              context,
              _game ? RiffMotion.gameSettle : RiffMotion.settle,
            ),
            curve: _game ? RiffMotion.gameSpring : RiffMotion.ease,
            alignment: Alignment.topCenter,
            child: swap,
          )
        : swap;
  }
}

Widget _gameTransition(Widget child, Animation<double> animation) =>
    FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: SlideTransition(
        position: animation.drive(
          Tween(
            begin: const Offset(0, .035),
            end: Offset.zero,
          ).chain(CurveTween(curve: RiffMotion.gameSpring)),
        ),
        child: ScaleTransition(
          scale: animation.drive(
            Tween(
              begin: .97,
              end: 1.0,
            ).chain(CurveTween(curve: RiffMotion.gameSpring)),
          ),
          child: child,
        ),
      ),
    );

class MotionEntrance extends StatelessWidget {
  final Widget child;
  final int delayMs;
  final double offsetY;
  final bool _game;
  const MotionEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.offsetY = 8,
  }) : _game = false;
  const MotionEntrance.game({super.key, required this.child, this.delayMs = 0})
    : _game = true,
      offsetY = 18;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final totalMs =
        (_game ? RiffMotion.gameSettle.inMilliseconds : 280) + delayMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: RiffMotion.duration(context, Duration(milliseconds: totalMs)),
      curve: Interval(
        delayMs / totalMs,
        1,
        curve: _game ? Curves.linear : RiffMotion.ease,
      ),
      builder: (_, value, child) => Opacity(
        opacity: _game ? Curves.easeOutCubic.transform(value) : value,
        child: Transform.translate(
          offset: Offset(
            0,
            offsetY *
                (1 - (_game ? RiffMotion.gameSpring.transform(value) : value)),
          ),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Bounded rhythmic equalizer motif; settles smoothly without idle loops.
class EqualizerBars extends StatelessWidget {
  final bool active;
  final Color color;
  final int count;
  final double height;
  final double barWidth;
  final double gap;
  final double level;
  const EqualizerBars({
    super.key,
    this.active = true,
    required this.color,
    this.count = 4,
    this.height = 16,
    this.barWidth = 4,
    this.gap = 2.5,
    this.level = 1.0,
  });

  static const _rest = [.45, .88, .62, .96, .52, .78, .4];

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: active ? 1.0 : .35),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 360),
        curve: RiffMotion.ease,
        builder: (_, t, _) => SizedBox(
          height: height,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < count; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Builder(
                  builder: (_) {
                    final target = _rest[i % _rest.length];
                    final ratio = (target * (.5 + .5 * t) * level).clamp(
                      .24,
                      1.0,
                    );
                    return Container(
                      width: barWidth,
                      height: math.max(3.0, height * ratio),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(barWidth),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Finite subtle expanding pulse for countdown cues.
class BeatAura extends StatelessWidget {
  final Color color;
  final double size;
  final Object? trigger;
  const BeatAura({
    super.key,
    required this.color,
    this.size = 120,
    this.trigger,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(trigger),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 780),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) {
          if (t >= 1) return const SizedBox.shrink();
          return Container(
            width: size * (.92 + .30 * t),
            height: size * (.92 + .30 * t),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withValues(alpha: (1 - t) * .36),
                width: 2 * (1 - t) + .5,
              ),
            ),
          );
        },
      ),
    );
  }
}

class SmoothProgress extends StatelessWidget {
  final double? value;
  final Color? color;
  const SmoothProgress({super.key, this.value, this.color});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value ?? 0),
    duration: RiffMotion.duration(context, const Duration(milliseconds: 380)),
    curve: RiffMotion.progress,
    builder: (_, current, _) => LinearProgressIndicator(
      color: color,
      value: value == null ? null : current.clamp(0, 1),
      minHeight: 8,
      borderRadius: BorderRadius.circular(5),
    ),
  );
}

class RiffPageTransitions extends PageTransitionsBuilder {
  const RiffPageTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS) {
      return const CupertinoPageTransitionsBuilder().buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: SlideTransition(
        position: animation.drive(
          Tween(
            begin: const Offset(.04, 0),
            end: Offset.zero,
          ).chain(CurveTween(curve: RiffMotion.ease)),
        ),
        child: child,
      ),
    );
  }
}
