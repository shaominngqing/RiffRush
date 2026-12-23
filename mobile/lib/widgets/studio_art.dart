import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum StudioMark {
  play,
  search,
  trophy,
  create,
  join,
  library,
  artist,
  song,
  album,
  copy,
  ready,
  wait,
  loved,
  love,
  replay,
  share,
  edit,
  pause,
  close,
  next,
  shuffle,
  lock,
  headphones,
  externalLink,
  up,
  down,
  dash,
  miss,
  bolt,
  crown,
  disc,
  wave,
}

class StudioIcon extends StatelessWidget {
  final StudioMark mark;
  final double size;
  final Color? color;
  const StudioIcon(this.mark, {super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/studio/glyphs/${mark.name}.svg',
    colorFilter: ColorFilter.mode(
      color ?? IconTheme.of(context).color!,
      BlendMode.srcIn,
    ),
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}

enum StudioScene { home, search, room, loading }

class StudioCover extends StatelessWidget {
  final StudioScene scene;
  final Widget child;
  final Color? borderTint;
  final String artwork;
  const StudioCover(
    this.scene, {
    super.key,
    required this.child,
    this.borderTint,
    this.artwork = '',
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: borderTint ?? Colors.white.withValues(alpha: .10),
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFFFF2E7E).withValues(alpha: .10),
          blurRadius: 28,
          offset: const Offset(0, 12),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/studio/scenes/${scene.name}.webp',
              alignment: const Alignment(.25, 0),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
          if (artwork.isNotEmpty)
            Positioned.fill(
              child: Image.network(
                artwork,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xEB090712),
                    Color(0x9E090712),
                    Color(0x28090712),
                  ],
                  stops: [0, .5, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 360 ? 16 : 22,
            ),
            child: child,
          ),
        ],
      ),
    ),
  );
}
