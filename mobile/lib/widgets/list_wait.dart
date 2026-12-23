import 'package:flutter/material.dart';
import 'theme.dart';

class ListWait extends StatelessWidget {
  final String label;
  final bool music;
  const ListWait(this.label, {super.key, this.music = false});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: label,
    excludeSemantics: true,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _SkeletonRow(titleWidth: .57),
              const SizedBox(height: 12),
              music ? const RiffWait.vinyl(size: 88) : const RiffWait(size: 72),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(color: paper),
              ),
              const SizedBox(height: 16),
              const _SkeletonRow(titleWidth: .43),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SkeletonRow extends StatelessWidget {
  final double titleWidth;
  const _SkeletonRow({required this.titleWidth});

  @override
  Widget build(BuildContext context) {
    final fill = BoxDecoration(
      color: muted.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(8),
    );
    return Row(
      children: [
        Container(width: 42, height: 42, decoration: fill),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (width, height) in [(titleWidth, 9.0), (.28, 6.0)])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: FractionallySizedBox(
                    widthFactor: width,
                    child: Container(height: height, decoration: fill),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
