import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'brand.dart' show rushType;

enum _Opening { dock, play }

class LaunchGate extends StatefulWidget {
  const LaunchGate({super.key, required this.child});
  final Widget child;

  static GlobalKey? brandKeyOf(BuildContext context) =>
      context.findAncestorStateOfType<_LaunchGateState>()?.brandKey;

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate>
    with SingleTickerProviderStateMixin {
  final brandKey = GlobalKey();
  final opening = math.Random().nextBool() ? _Opening.dock : _Opening.play;
  late final motion =
      AnimationController(
        vsync: this,
        duration: Duration(
          milliseconds: opening == _Opening.dock ? 1140 : 1080,
        ),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => showing = false);
        }
      });
  bool showing = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      showing = false;
      motion.stop();
    } else if (showing && !motion.isAnimating) {
      motion.forward();
    }
  }

  Rect? brandBounds() {
    final box = brandKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(
          Offset.zero,
          ancestor: context.findRenderObject(),
        ) &
        box.size;
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(excluding: showing, child: widget.child),
      if (showing)
        Semantics(
          button: true,
          label: '进入 RiffRush',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => motion.value = 1,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _OpeningPainter(opening, motion, brandBounds),
              ),
            ),
          ),
        ),
    ],
  );
}

double _phase(double t, double a, double b) => ((t - a) / (b - a)).clamp(0, 1);
double _ease(double x) => x * x * (3 - 2 * x);
double _out(double x) => 1 - (1 - x) * (1 - x) * (1 - x);
double _mix(double a, double b, double t) => a + (b - a) * t;

class _OpeningPainter extends CustomPainter {
  _OpeningPainter(this.opening, this.motion, this.brandBounds)
    : super(repaint: motion);
  final _Opening opening;
  final AnimationController motion;
  final Rect? Function() brandBounds;
  static const ink = Color(0xff090712),
      mint = Color(0xff2ee8b6),
      paper = Color(0xfff9f6ff);
  // The shapes and gradient stops use the 100-unit coordinate system of mark.svg.
  static final body = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(15, 86)
    ..lineTo(23, 16)
    ..lineTo(56, 16)
    ..cubicTo(74, 16, 84, 25, 81, 40)
    ..cubicTo(79, 52, 69, 59, 54, 61)
    ..lineTo(37, 61)
    ..lineTo(34, 86)
    ..close()
    ..moveTo(39, 29)
    ..lineTo(37, 49)
    ..lineTo(58, 39)
    ..close();
  static final leg = Path()
    ..moveTo(44, 55)
    ..lineTo(66, 55)
    ..lineTo(86, 86)
    ..lineTo(61, 86)
    ..lineTo(49, 67)
    ..lineTo(39, 67)
    ..close();
  static final pulse =
      (Path()
            ..moveTo(84, 22)
            ..cubicTo(91, 29, 93, 39, 90, 49))
          .computeMetrics()
          .first;
  static final pinkFill = ui.Gradient.linear(
    const Offset(14, 14),
    const Offset(82, 66),
    const [Color(0xffff2e7e), Color(0xffff6b9d)],
  );
  static final goldFill = ui.Gradient.linear(
    const Offset(42, 54),
    const Offset(88, 88),
    const [Color(0xffffe082), Color(0xffff9f1c)],
  );

  void mark(
    Canvas c,
    Offset at,
    double side, {
    double r = 1,
    double k = 1,
    double s = 1,
  }) {
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(side / 100);
    void piece(
      Path path,
      ui.Shader shader,
      double t,
      Offset from,
      double tilt,
    ) {
      if (t <= 0) return;
      final rest = t == 1 ? 0.0 : math.exp(-7 * t) * math.cos(8 * t);
      c.save();
      c.translate(from.dx * rest + 47, from.dy * rest + 51);
      c.rotate(tilt * rest);
      c.translate(-47, -51);
      c.drawPath(
        path,
        Paint()
          ..shader = shader
          ..color = Colors.white.withValues(alpha: _out((t * 2.3).clamp(0, 1))),
      );
      c.restore();
    }

    piece(body, pinkFill, r, const Offset(-39, -13), -.16);
    piece(leg, goldFill, k, const Offset(40, 34), .26);
    if (s > 0) {
      final paint = Paint()
        ..color = mint.withValues(alpha: (s * 5).clamp(0, 1));
      c.drawPath(
        pulse.extractPath(0, pulse.length * _out(s)),
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
      c.drawCircle(
        const Offset(88, 60),
        3.5 * _out(_phase(s, .43, 1)),
        paint..style = PaintingStyle.fill,
      );
    }
    c.restore();
  }

  void label(
    Canvas c,
    Offset at,
    double size, {
    double alpha = 1,
    bool centered = true,
    bool tagline = false,
    double? maxWidth,
  }) {
    if (alpha <= 0) return;
    final text = TextPainter(
      text: TextSpan(
        text: tagline ? '听见旋律 · 抢先一步' : 'RiffRush',
        style:
            (tagline
                    ? const TextStyle(
                        fontWeight: FontWeight.w500,
                        height: 1,
                        fontFamilyFallback: kIsWeb ? ['RiffPreviewCJK'] : null,
                      )
                    : rushType)
                .copyWith(
                  fontSize: size,
                  color: (tagline ? const Color(0xffddc9da) : paper).withValues(
                    alpha: alpha,
                  ),
                ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = maxWidth == null ? 1.0 : math.min(1.0, maxWidth / text.width);
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(scale);
    text.paint(c, Offset(centered ? -text.width / 2 : 0, -text.height / 2));
    c.restore();
    text.dispose();
  }

  static Path wedge(Offset center, double scale) => Path()
    ..addPolygon([
      center + const Offset(-17 / 3, -10) * scale,
      center + const Offset(-23 / 3, 10) * scale,
      center + const Offset(40 / 3, 0) * scale,
    ], true);

  @override
  void paint(Canvas c, Size size) {
    final t = motion.value * motion.duration!.inMilliseconds;
    final bounds = Offset.zero & size;
    final mid = bounds.center;
    final u = math.min(1.35, math.min(size.width / 390, size.height / 640));
    Offset point(double x, double y) => mid + Offset(x - 195, y - 422) * u;
    void halo(Offset center, double radius, Color color) => c.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(center, radius, [
          color,
          color.withAlpha(0),
        ]),
    );

    if (opening == _Opening.play) {
      final settle = _out(_phase(t, 0, 340));
      final origin = point(42, 271 + 13 * (1 - settle));
      final side = _mix(187, 201, settle) * u;
      final p = _ease(_phase(t, 475, 1080));
      final hole = wedge(
        Offset.lerp(origin + Offset(44 + 2 / 3, 39) * (side / 100), mid, p)!,
        side / 100 + math.max(size.width / 7, size.height / 7) * p * p,
      );
      c.save();
      if (t >= 395) {
        c.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(bounds)
            ..addPath(hole, Offset.zero),
        );
      }
      c.drawColor(const Color(0xff170e22), BlendMode.srcOver);
      halo(point(115, 363), 310 * u, const Color(0x80632240));
      for (var i = 0; i < 3; i++) {
        c.drawPath(
          wedge(point(247 + 8 * (1 - settle), 396), (24 + i * 2.8) * u),
          Paint()
            ..color = const Color(
              0xffff699c,
            ).withValues(alpha: const [.34, .20, .11][i])
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = (i == 0 ? 1.6 : 1.2) * u,
        );
      }
      mark(c, origin, side);
      final lift = _out(_phase(t, 40, 315));
      label(
        c,
        point(63, 483 + 16 * (1 - lift)),
        57 * u,
        centered: false,
        alpha: lift,
      );
      label(
        c,
        point(65, 532),
        15 * u,
        centered: false,
        tagline: true,
        alpha: _phase(t, 125, 345),
      );
      c.restore();
      final rim = math.sin(math.pi * _phase(t, 395, 920));
      if (rim > .001) {
        c.drawPath(
          hole,
          Paint()
            ..color = mint.withValues(alpha: .85 * rim)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 * u * rim,
        );
      }
      return;
    }

    final drift = _ease(_phase(t, 650, 1090)),
        release = _ease(_phase(t, 685, 1030)),
        handoff = _ease(_phase(t, 1010, 1140));
    final target = brandBounds() ?? const Rect.fromLTWH(20, 12, 170, 37.2);
    final markSize = target.height;
    final wordWidth = math.max(0.0, target.width - markSize - 5);
    final wordEnd = Offset(target.right - wordWidth / 2, target.center.dy);
    final wordCenter = Offset(
      _mix(mid.dx, wordEnd.dx, drift) + 40 * u * math.sin(math.pi * drift),
      _mix(point(195, 485).dy, wordEnd.dy, _ease(_phase(t, 700, 1100))),
    );
    final edge = wordCenter.dy + (30 - 155 * handoff) * u;
    c.drawRect(
      bounds,
      Paint()
        ..shader =
            ui.Gradient.linear(Offset(0, edge), Offset(0, edge + 120 * u), [
              ink.withValues(alpha: 1 - handoff),
              ink.withValues(alpha: (1 - release) * (1 - handoff)),
            ]),
    );
    halo(
      point(183, 385),
      221 * u,
      const Color(0xff73254c).withValues(alpha: .30 * (1 - release)),
    );
    final hit = _phase(t, 145, 425);
    if (hit > 0 && hit < 1) {
      c.save();
      final at = point(192, 403);
      c.translate(at.dx, at.dy);
      c.scale(u);
      c.rotate(.23);
      final x = -87 + 48 * _out(hit);
      for (final (dy, length, color) in [
        (-14.0, 36.0, const Color(0xfff72b79)),
        (-5.0, 21.0, const Color(0xffff78a4)),
      ]) {
        c.drawLine(
          Offset(x - length * (1 - hit), dy),
          Offset(x, dy),
          Paint()
            ..color = color.withValues(alpha: .62 * math.sin(math.pi * hit))
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round,
        );
      }
      c.restore();
    }
    final origin =
        Offset.lerp(point(107, 295), target.topLeft, drift)! -
        Offset(13 * u * math.sin(math.pi * drift), 0);
    final side = _mix(168 * u, markSize, drift);
    if (handoff > 0) {
      c.saveLayer(
        origin & Size.square(side),
        Paint()..color = Colors.white.withValues(alpha: 1 - handoff),
      );
    }
    mark(
      c,
      origin,
      side,
      r: _phase(t, 0, 315),
      k: _phase(t, 85, 390),
      s: _phase(t, 245, 515),
    );
    if (handoff > 0) c.restore();
    final enter = _out(_phase(t, 170, 430));
    label(
      c,
      wordCenter + Offset(0, 14 * u * (1 - enter)),
      _mix(51 * u, markSize / 1.24, drift),
      alpha: enter * (1 - handoff),
      maxWidth: _mix(size.width, wordWidth, drift),
    );
  }

  @override
  bool shouldRepaint(_OpeningPainter old) =>
      old.opening != opening || old.motion != motion;
}
