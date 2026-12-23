import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/backend.dart';
import 'motion.dart';
import 'theme.dart';

Future<void> editProfile(BuildContext context, AppState state) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ProfileSheet(state: state),
    );

class _ProfileSheet extends StatefulWidget {
  final AppState state;
  const _ProfileSheet({required this.state});
  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final name = TextEditingController(
    text:
        widget.state.guest?.nickname ??
        widget.state.prefs.getString('nickname') ??
        '',
  );
  late int avatar = widget.state.avatar;
  late final avatarOrder = List.generate(avatarNames.length, (i) => i)
    ..shuffle();
  int batchStart = 0;
  bool saving = false;
  String? error;
  List<String> suggestions = const [];
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (name.text.trim().isEmpty) {
      setState(() => error = '先写一个昵称吧');
      return;
    }
    setState(() {
      saving = true;
      error = null;
      suggestions = const [];
    });
    try {
      await widget.state.saveProfile(name.text.trim(), avatar);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e.toString();
          suggestions = e is ApiException ? e.suggestions : const [];
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    duration: RiffMotion.duration(context, const Duration(milliseconds: 180)),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '玩家资料',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                ),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context),
                icon: const StudioIcon(StudioMark.close, size: 21),
              ),
            ],
          ),
          const Text(
            '昵称全服唯一，改名后战绩会同步更新。',
            style: TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          StudioSurface(
            padding: const EdgeInsets.all(14),
            color: panelRaised,
            child: Row(
              children: [
                Avatar(avatar, radius: 26, ringColor: pink),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '当前乐手形象',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        avatarNames[avatar],
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: saving
                      ? null
                      : () => setState(() {
                          batchStart = (batchStart + 6) % avatarOrder.length;
                        }),
                  icon: const StudioIcon(
                    StudioMark.shuffle,
                    size: 21,
                    color: gold,
                  ),
                  label: const Text(
                    '换一批',
                    style: TextStyle(color: gold, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in avatarOrder.skip(batchStart).take(6))
                Semantics(
                  selected: avatar == i,
                  child: AnimatedScale(
                    scale: avatar == i ? 1.08 : 1.0,
                    duration: RiffMotion.duration(context, RiffMotion.quick),
                    curve: RiffMotion.snappy,
                    child: IconButton(
                      tooltip: avatarNames[i],
                      onPressed: saving ? null : () => setState(() => avatar = i),
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(3),
                        backgroundColor: avatar == i
                            ? pink.withValues(alpha: .16)
                            : panel,
                        side: BorderSide(
                          color: avatar == i ? pink : surfaceEdge,
                          width: avatar == i ? 2 : 1,
                        ),
                      ),
                      icon: Avatar(i, radius: 21),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: name,
            enabled: !saving,
            maxLength: 16,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: '昵称',
              hintText: '给自己取个响亮的名字',
            ),
            onSubmitted: (_) => save(),
          ),
          MotionSwap(
            resize: true,
            child: error == null
                ? const SizedBox.shrink()
                : Padding(
                    key: ValueKey(error),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(error!, style: const TextStyle(color: pink)),
                  ),
          ),
          if (suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final suggestion in suggestions)
                    ActionChip(
                      label: Text(suggestion),
                      onPressed: () => setState(() {
                        name.value = TextEditingValue(
                          text: suggestion,
                          selection: TextSelection.collapsed(
                            offset: suggestion.length,
                          ),
                        );
                        error = null;
                        suggestions = const [];
                      }),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: saving ? null : save,
            child: MotionSwap(
              child: Text(saving ? '保存中…' : '保存', key: ValueKey(saving)),
            ),
          ),
        ],
      ),
    ),
  );
}
