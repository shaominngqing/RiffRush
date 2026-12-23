import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
export 'launch_gate.dart' show LaunchGate;

const rushType = TextStyle(
  fontFamily: 'RushDisplay',
  fontWeight: FontWeight.w800,
  fontFeatures: [FontFeature.tabularFigures()],
  height: 1,
  letterSpacing: 0,
);

const gameNumberType = TextStyle(
  fontFamily: 'BarlowCondensed',
  fontWeight: FontWeight.w900,
  fontStyle: FontStyle.italic,
  height: 1,
  letterSpacing: -.5,
);

class RiffMark extends StatelessWidget {
  final double size;
  const RiffMark({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/brand/mark.svg',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class RiffWait extends StatelessWidget {
  final String _asset;
  final double size;
  final String? label;
  const RiffWait({super.key, this.size = 40, this.label}) : _asset = 'beat';
  const RiffWait.vinyl({super.key, this.size = 56, this.label})
    : _asset = 'vinyl';

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context) ? '-still' : '';
    return Image.asset(
      'assets/brand/wait/$_asset$still.webp',
      width: size,
      height: size,
      semanticLabel: label,
      excludeFromSemantics: label == null,
    );
  }
}

class Brand extends StatelessWidget {
  final double size;
  const Brand({super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'RiffRush',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RiffMark(size: size * 1.24),
        const SizedBox(width: 5),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'RiffRush',
              textScaler: TextScaler.noScaling,
              style: rushType.copyWith(
                fontSize: size,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFF9F6FF),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
