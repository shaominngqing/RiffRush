import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/motion.dart';
import '../widgets/theme.dart';
import 'global_rankings.dart';
import '../widgets/result_leaderboard.dart';
import 'catalog.dart' show Artwork;

class LeaderboardScreen extends StatefulWidget {
  final AppState state;
  final bool embedded, active;
  final String? initialScope, initialPeriod;
  final int classicVersion;
  final CatalogEntry? entry;
  const LeaderboardScreen({
    super.key,
    required this.state,
    this.embedded = false,
    this.active = true,
    this.initialScope,
    this.initialPeriod,
    this.entry,
    this.classicVersion = 3,
  });
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  String get scope => widget.entry!.key;
  static const period = 'all';
  late Future<Leaderboard> ranking;
  int offset = 0;
  final myRow = GlobalKey();
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> showPage(int start, {bool locate = false}) async {
    if (start != offset) {
      setState(() {
        offset = start;
        ranking = load();
      });
      if (!locate && scroll.hasClients) scroll.jumpTo(0);
      await ranking.then<void>((_) {}, onError: (Object _) {});
      if (!mounted) return;
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final target = myRow.currentContext;
    if (locate && target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: .45,
        duration: RiffMotion.duration(
          context,
          const Duration(milliseconds: 220),
        ),
      );
    }
  }

  (String, String)? displayed;
  Future<Leaderboard> load() => widget.state.backend.board(
    period,
    scope,
    classicVersion: widget.classicVersion,
    offset: offset,
  );
  Future<void> refresh() async {
    setState(() => ranking = load());
    await ranking.then<void>((_) {}, onError: (Object _) {});
  }

  @override
  void didUpdateWidget(LeaderboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) displayed = null;
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.state, builder: buildBoard);

  Widget buildBoard(BuildContext context, Widget? _) {
    final entry = widget.entry;
    if (entry == null) {
      final global = GlobalRankings(
        state: widget.state,
        active: widget.active,
        classicVersion: widget.classicVersion,
        defaultScope: widget.initialScope ?? widget.state.content.boardScope,
        defaultPeriod: widget.initialPeriod ?? widget.state.content.boardPeriod,
      );
      return widget.embedded
          ? global
          : Scaffold(
              appBar: AppBar(toolbarHeight: 44),
              body: SafeArea(child: global),
            );
    }
    if (displayed != (scope, period)) {
      displayed = (scope, period);
      ranking = load();
    }
    final content = RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Artwork(url: entry.artwork),
            title: Text('${entry.title}挑战榜', style: sectionTitle),
            subtitle: Text(
              '${entry.kind == 'artist'
                  ? '歌手'
                  : entry.kind == 'album'
                  ? '专辑'
                  : '歌单'}专场 · 经典抢答',
            ),
          ),
          FutureBuilder<Leaderboard>(
            key: ValueKey((scope, period, offset)),
            future: ranking,
            builder: (_, snap) {
              if (snap.hasError) {
                return EmptyState(
                  title: '榜单加载失败',
                  subtitle: '请检查连接后重试。',
                  retry: refresh,
                );
              }
              final board = snap.data;
              if (board == null) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: RiffWait(label: '正在读取榜单')),
                );
              }
              final mine = board.mine;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StudioSurface(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '我的专场最佳',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              Text(
                                mine == null ? '暂未上榜' : formatScore(mine.score),
                                style: mine == null
                                    ? sectionTitle
                                    : gameNumberType.copyWith(
                                        fontSize: 36,
                                        color: gold,
                                      ),
                              ),
                              if (mine != null)
                                Text(
                                  '第 ${mine.rank} 名 / ${board.total} 人',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (mine != null)
                          TextButton(
                            onPressed: () => showPage(
                              (mine.rank - 1) ~/ 50 * 50,
                              locate: true,
                            ),
                            child: const Text('定位到我'),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('全部时间'),
                        Text(
                          '${board.total} 位玩家',
                          style: const TextStyle(color: muted),
                        ),
                      ],
                    ),
                  ),
                  if (board.entries.isEmpty) const Text('榜首虚位以待'),
                  for (final row in board.entries)
                    EntryRankRow(
                      key: row.uid == mine?.uid ? myRow : ValueKey(row.uid),
                      entry: row,
                      mine: row.uid == mine?.uid,
                      boardTitle: entry.title,
                    ),
                  if (board.total > 50)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: offset == 0
                              ? null
                              : () => showPage(offset - 50),
                          child: const Text('上一页'),
                        ),
                        Text(
                          '${offset ~/ 50 + 1} / ${(board.total + 49) ~/ 50}',
                        ),
                        TextButton(
                          onPressed: offset + 50 >= board.total
                              ? null
                              : () => showPage(offset + 50),
                          child: const Text('下一页'),
                        ),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: content,
      ),
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(toolbarHeight: 44, title: const Text('专场排行榜')),
            body: StageBackdrop(
              accent: gold,
              child: SafeArea(child: body),
            ),
          );
  }
}
