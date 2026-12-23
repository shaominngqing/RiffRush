import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'motion.dart';
export 'brand.dart';
import 'studio_art.dart';
export 'studio_art.dart';

const ink = Color(0xFF090712);
const panel = Color(0xFF211A2E);
const panelRaised = Color(0xFF362C46);
const pink = Color(0xFFFF2E7E);
const gold = Color(0xFFFFC857);
const mint = Color(0xFF2EE8B6);
const violet = Color(0xFF8B5CF6);
const muted = Color(0xFFC5B7D3);
const paper = Color(0xFFF9F6FF);
const surfaceEdge = Color(0xFF433750);
const lilac = Color(0xFFE2D5FA);
const coverRadius = 20.0;
const _previewFontFallback = kIsWeb ? ['RiffPreviewCJK'] : null;

const sectionTitle = TextStyle(
  fontSize: 18,
  height: 1.3,
  fontWeight: FontWeight.w700,
  letterSpacing: -.2,
);
final _scoreGroup = RegExp(r'(\d)(?=(?:\d{3})+\.)');
String formatScore(double score) =>
    score.toStringAsFixed(1).replaceAllMapped(_scoreGroup, (m) => '${m[1]},');

const coverTitle = TextStyle(
  color: paper,
  fontSize: 30,
  height: 1.15,
  fontWeight: FontWeight.w800,
  letterSpacing: -.5,
);

const avatarNames = [
  '耳机橘猫',
  '主唱蝙蝠',
  '贝斯鳄鱼',
  '鼓手河豚',
  '黑胶小熊猫',
  '话筒鹦鹉',
  '耳机虎鲸',
  '墨镜火烈鸟',
  '蜜糖棕熊',
  '墨镜青蛙',
  '铃鼓狐狸',
  '垂耳兔歌手',
  '耳机企鹅',
  '领结大象',
  '混音浣熊',
  '八爪章鱼',
  '摇滚狮子',
  '花斑豚鼠',
  '巨嘴鸟乐手',
  '棉花绵羊',
  '磁带变色龙',
  '口琴小鹿',
  '耳机小獾',
  '墨镜海豹',
];

ThemeData riffTheme() => ThemeData(
  useMaterial3: true,
  visualDensity: VisualDensity.standard,
  fontFamilyFallback: _previewFontFallback,
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
  ),
  actionIconTheme: ActionIconThemeData(
    backButtonIconBuilder: (_) => const RotatedBox(
      quarterTurns: 2,
      child: StudioIcon(StudioMark.next, size: 22),
    ),
    closeButtonIconBuilder: (_) => const StudioIcon(StudioMark.close, size: 22),
  ),
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {
      TargetPlatform.android: RiffPageTransitions(),
      TargetPlatform.iOS: RiffPageTransitions(),
      TargetPlatform.macOS: RiffPageTransitions(),
      TargetPlatform.windows: RiffPageTransitions(),
      TargetPlatform.linux: RiffPageTransitions(),
    },
  ),
  brightness: Brightness.dark,
  scaffoldBackgroundColor: ink,
  colorScheme: const ColorScheme.dark(
    primary: pink,
    onPrimary: ink,
    secondary: gold,
    tertiary: mint,
    surface: panel,
    onSurface: paper,
    error: Color(0xFFFF6B8B),
  ),
  textTheme: ThemeData.dark().textTheme.apply(
    fontFamilyFallback: _previewFontFallback,
    bodyColor: paper,
    displayColor: paper,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    centerTitle: false,
    foregroundColor: paper,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Color(0xFF141022),
    surfaceTintColor: Colors.transparent,
    dragHandleColor: Color(0xFF3E3356),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: const Color(0xFF161124),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(22),
      side: BorderSide(color: Colors.white.withValues(alpha: .10)),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: panelRaised,
    selectedColor: paper,
    showCheckmark: false,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
    labelStyle: TextStyle(
      fontFamilyFallback: _previewFontFallback,
      color: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected) ? ink : paper,
      ),
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
  ),
  sliderTheme: SliderThemeData(
    trackHeight: 8,
    activeTrackColor: pink,
    inactiveTrackColor: surfaceEdge,
    thumbColor: paper,
    overlayColor: pink.withValues(alpha: .16),
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: pink,
      foregroundColor: ink,
      disabledBackgroundColor: Colors.white.withValues(alpha: .08),
      disabledForegroundColor: muted.withValues(alpha: .6),
      elevation: 0,
      minimumSize: const Size(48, 50),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      textStyle: const TextStyle(
        fontFamilyFallback: _previewFontFallback,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 50),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      foregroundColor: paper,
      backgroundColor: panelRaised,
      side: BorderSide.none,
      textStyle: const TextStyle(
        fontFamilyFallback: _previewFontFallback,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: paper,
      textStyle: const TextStyle(
        fontFamilyFallback: _previewFontFallback,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: panel,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: pink, width: 2),
    ),
    hintStyle: const TextStyle(color: muted),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: paper,
    contentTextStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ),
  dividerTheme: DividerThemeData(
    color: Colors.white.withValues(alpha: .08),
    thickness: .8,
  ),
);

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
  );
}

/// A shared single-choice control for switching views or game modes.
class StudioSegmented<T> extends StatelessWidget {
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T>? onChanged;
  final StudioMark Function(T)? iconFor;
  const StudioSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.iconFor,
  });

  @override
  Widget build(BuildContext context) {
    final index = options.keys.toList().indexOf(selected);
    return Material(
      color: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: AlignmentDirectional(
                  options.length == 1
                      ? 0
                      : 2 * index / (options.length - 1) - 1,
                  0,
                ),
                duration: RiffMotion.duration(context, RiffMotion.quick),
                curve: RiffMotion.ease,
                child: FractionallySizedBox(
                  widthFactor: 1 / options.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: lilac,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final item in options.entries)
                  Expanded(
                    child: Semantics(
                      selected: item.key == selected,
                      inMutuallyExclusiveGroup: true,
                      child: TextButton(
                        onPressed: onChanged == null
                            ? null
                            : () {
                                if (selected != item.key) onChanged!(item.key);
                              },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          foregroundColor: item.key == selected ? ink : muted,
                          textStyle: const TextStyle(
                            fontFamilyFallback: _previewFontFallback,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (iconFor != null) ...[
                              StudioIcon(
                                iconFor!(item.key),
                                size: 21,
                                color: item.key == selected ? ink : muted,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Flexible(
                              child: Text(
                                item.value,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Subtle ambient stage lighting behind dark studio pages.
class StageBackdrop extends StatelessWidget {
  final Widget child;
  final Color accent;
  const StageBackdrop({super.key, required this.child, this.accent = pink});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: ink),
      IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              top: -120,
              right: -90,
              child: AnimatedContainer(
                duration: RiffMotion.duration(
                  context,
                  const Duration(milliseconds: 420),
                ),
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [accent.withValues(alpha: .13), Colors.transparent],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 220,
              left: -140,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [violet.withValues(alpha: .09), Colors.transparent],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      child,
    ],
  );
}

/// A studio panel with an optional accent border.
class StudioSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final Gradient? gradient;
  const StudioSurface({
    super.key,
    required this.child,
    this.padding,
    this.radius = 16,
    this.color,
    this.borderColor,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: gradient == null ? (color ?? panel) : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      border: borderColor == null ? null : Border.all(color: borderColor!),
    ),
    child: child,
  );
}

class Avatar extends StatelessWidget {
  final int index;
  final double radius;
  final Color? ringColor;
  const Avatar(this.index, {super.key, this.radius = 22, this.ringColor});
  @override
  Widget build(BuildContext context) {
    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: panelRaised,
      backgroundImage: AssetImage('assets/avatars/$index.webp'),
    );
    if (ringColor == null) return avatar;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ringColor!, width: 1.5),
      ),
      child: avatar,
    );
  }
}

class PageFrame extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;
  const PageFrame({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      actions: actions,
    ),
    body: StageBackdrop(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  final StudioMark icon;
  final String title, subtitle;
  final VoidCallback? retry;
  const EmptyState({
    super.key,
    this.icon = StudioMark.headphones,
    required this.title,
    required this.subtitle,
    this.retry,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: panelRaised,
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: Center(child: StudioIcon(icon, size: 30, color: muted)),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.55, fontSize: 14),
        ),
        if (retry != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: OutlinedButton.icon(
              onPressed: retry,
              icon: const StudioIcon(StudioMark.replay, size: 20),
              label: const Text('重新连接'),
            ),
          ),
      ],
    ),
  );
}

class Vinyl extends StatelessWidget {
  final double size;
  final bool playing;
  const Vinyl({super.key, this.size = 190, this.playing = false});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _VinylPainter(),
      child: Center(
        child: StudioIcon(
          playing ? StudioMark.headphones : StudioMark.song,
          color: ink,
          size: size * .17,
        ),
      ),
    ),
  );
}

class _VinylPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF3E3354), Color(0xFF130E1D), Color(0xFF2B2240)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
    for (double radius = .48; radius < .97; radius += .07) {
      canvas.drawCircle(
        center,
        r * radius,
        Paint()
          ..color = paper.withValues(alpha: .09)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(center, r * .4, Paint()..color = pink);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r * .32),
      -math.pi * .8,
      math.pi * .75,
      false,
      Paint()
        ..color = gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .12,
    );
  }

  @override
  bool shouldRepaint(_VinylPainter oldDelegate) => false;
}

class Waveform extends StatelessWidget {
  final List<double> peaks;
  final double progress;
  const Waveform({super.key, required this.peaks, required this.progress});
  @override
  Widget build(BuildContext context) => Semantics(
    label: '真实音频波形，已播放 ${(progress * 10).toStringAsFixed(1)} 秒',
    child: SizedBox(
      width: 300,
      height: 38,
      child: CustomPaint(painter: _WavePainter(peaks, progress)),
    ),
  );
}

class _WavePainter extends CustomPainter {
  final List<double> peaks;
  final double progress;
  _WavePainter(this.peaks, this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final maxPeak = peaks.reduce(math.max);
    final paint = Paint()
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    const count = 36;
    for (var i = 0; i < count; i++) {
      final start = i * peaks.length ~/ count;
      final end = ((i + 1) * peaks.length ~/ count).clamp(
        start + 1,
        peaks.length,
      );
      final value = peaks.sublist(start, end).reduce(math.max);
      final height = maxPeak == 0
          ? 1.0
          : math.max(1.0, value / maxPeak * size.height);
      paint.color = i / count <= progress ? pink : muted.withValues(alpha: .3);
      final x = (i + .5) * size.width / count;
      canvas.drawLine(
        Offset(x, (size.height - height) / 2),
        Offset(x, (size.height + height) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.progress != progress || old.peaks != peaks;
}
