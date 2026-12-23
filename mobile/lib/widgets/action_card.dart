import 'package:flutter/material.dart';
import 'motion.dart';
import 'theme.dart';

class ActionCard extends StatefulWidget {
  final String title;
  final String? subtitle;
  final StudioMark icon;
  final Color accent;
  final Widget? trailing;
  final VoidCallback? onTap;
  const ActionCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    this.accent = gold,
    this.trailing,
    this.onTap,
  });
  @override
  State<ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<ActionCard> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final tint = enabled ? widget.accent : muted;
    final compact = widget.trailing is SizedBox;
    return AnimatedOpacity(
      opacity: pressed ? .82 : 1.0,
      duration: RiffMotion.duration(context, const Duration(milliseconds: 110)),
      child: AnimatedScale(
        scale: pressed ? .986 : 1,
        duration: RiffMotion.duration(
          context,
          const Duration(milliseconds: 140),
        ),
        curve: RiffMotion.ease,
        child: Material(
          color: pressed ? panelRaised : panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.white.withValues(alpha: .04),
            onTap: widget.onTap,
            onTapDown: !enabled ? null : (_) => setState(() => pressed = true),
            onTapUp: (_) => setState(() => pressed = false),
            onTapCancel: () => setState(() => pressed = false),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 10 : 13,
                vertical: 12,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: StudioIcon(widget.icon, size: 25, color: ink),
                    ),
                  ),
                  SizedBox(width: compact ? 7 : 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: muted,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!compact) const SizedBox(width: 8),
                  widget.trailing ??
                      StudioIcon(StudioMark.next, size: 21, color: muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerIdentity extends StatelessWidget {
  final String nickname;
  final int avatar;
  final VoidCallback onEdit;
  final bool compact;
  const PlayerIdentity({
    super.key,
    required this.nickname,
    required this.avatar,
    required this.onEdit,
    this.compact = false,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label: '玩家 $nickname，修改昵称与头像',
    onTap: onEdit,
    button: true,
    excludeSemantics: true,
    child: Material(
      color: Colors.white.withValues(alpha: .07),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 24 : 14),
        side: BorderSide(color: Colors.white.withValues(alpha: .10), width: .8),
      ),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(compact ? 24 : 14),
        splashFactory: NoSplash.splashFactory,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 12,
            vertical: compact ? 8 : 9,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Avatar(avatar, radius: compact ? 14 : 16),
              const SizedBox(width: 8),
              if (compact)
                Flexible(
                  child: Text(
                    nickname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    '$nickname · 你',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (!compact) ...[
                const SizedBox(width: 10),
                const StudioIcon(StudioMark.edit, size: 18, color: muted),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
