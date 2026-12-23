import 'package:flutter/material.dart';
import 'motion.dart';
import 'theme.dart';

class StudioNavigation extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const StudioNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (StudioMark.play, '开玩'),
      (StudioMark.library, '发现'),
      (StudioMark.trophy, '排行榜'),
    ];
    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .36),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: AnimatedAlign(
                        alignment: Alignment(selected - 1.0, 0),
                        curve: RiffMotion.ease,
                        duration: RiffMotion.duration(
                          context,
                          const Duration(milliseconds: 220),
                        ),
                        child: FractionallySizedBox(
                          widthFactor: 1 / 3,
                          heightFactor: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF5A2843),
                              borderRadius: BorderRadius.circular(22),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final (index, item) in items.indexed)
                          Expanded(
                            child: Semantics(
                              selected: index == selected,
                              child: TextButton(
                                onPressed: () => onSelect(index),
                                style: ButtonStyle(
                                  splashFactory: NoSplash.splashFactory,
                                  overlayColor: WidgetStateProperty.resolveWith(
                                    (states) =>
                                        states.contains(WidgetState.focused) ||
                                            states.contains(WidgetState.hovered)
                                        ? paper.withValues(alpha: .05)
                                        : Colors.transparent,
                                  ),
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.symmetric(vertical: 7),
                                  ),
                                  shape: WidgetStatePropertyAll(
                                    RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                  ),
                                  foregroundBuilder: (context, states, child) =>
                                      AnimatedOpacity(
                                        duration: RiffMotion.duration(
                                          context,
                                          const Duration(milliseconds: 110),
                                        ),
                                        opacity:
                                            states.contains(WidgetState.pressed)
                                            ? .65
                                            : 1.0,
                                        child: child,
                                      ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    StudioIcon(
                                      item.$1,
                                      size: 25,
                                      color: index == selected
                                          ? const Color(0xFFFFABCA)
                                          : muted,
                                    ),
                                    const SizedBox(height: 2.5),
                                    Text(
                                      item.$2,
                                      style: TextStyle(
                                        color: index == selected
                                            ? paper
                                            : muted,
                                        fontWeight: index == selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        fontSize: 12,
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
            ),
          ),
        ),
      ),
    );
  }
}
