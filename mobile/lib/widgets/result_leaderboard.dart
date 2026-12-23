import 'package:flutter/material.dart';
import '../data/models.dart';
import 'action_card.dart';
import 'theme.dart';
import 'ranked_run.dart';

class ResultLeaderboard extends StatelessWidget {
  final String title;
  final String? runId;
  final Future<Leaderboard>? board;
  final RunStanding? standing;
  final VoidCallback onOpen, onRetry;
  const ResultLeaderboard({
    super.key,
    required this.title,
    this.runId,
    required this.board,
    this.standing,
    required this.onOpen,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const StudioIcon(StudioMark.trophy, color: gold, size: 19),
              const SizedBox(width: 8),
              Expanded(child: Text('$title挑战榜', style: sectionTitle)),
              const Text('完整榜单', style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(width: 4),
              const StudioIcon(StudioMark.next, color: muted, size: 14),
            ],
          ),
        ),
      ),
      FutureBuilder<Leaderboard>(
        future: board,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError) {
            return ActionCard(
              icon: StudioMark.replay,
              title: '排名暂未取到',
              subtitle: '点这里重新加载',
              onTap: onRetry,
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const StudioSurface(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  RiffWait(size: 24),
                  SizedBox(width: 10),
                  Text('正在加载榜单', style: TextStyle(color: muted)),
                ],
              ),
            );
          }
          final top = data.entries.take(3);
          final mine = data.mine;
          final entries = [
            ...top,
            if (mine != null && !top.any((e) => e.uid == mine.uid)) mine,
          ];
          if (entries.isEmpty) {
            return const StudioSurface(
              padding: EdgeInsets.all(16),
              child: Text('榜首虚位以待', style: TextStyle(color: muted)),
            );
          }
          const labelStyle = TextStyle(fontSize: 11, color: muted);
          return ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: ColoredBox(
              color: const Color(0xff1c1724),
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        Text('名次', style: labelStyle),
                        SizedBox(width: 14),
                        Expanded(child: Text('玩家', style: labelStyle)),
                        Text('个人最佳分数', style: labelStyle),
                      ],
                    ),
                  ),
                  for (final entry in entries)
                    EntryRankRow(
                      entry: entry,
                      mine: entry.uid == mine?.uid,
                      boardTitle: title,
                      movement:
                          entry.uid == mine?.uid &&
                              entry.gameId == runId &&
                              entry.rank == standing?.rank
                          ? standing?.movement
                          : null,
                    ),
                  if (mine == null)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('你暂未上榜', style: labelStyle),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ],
  );
}

class EntryRankRow extends StatelessWidget {
  final RankEntry entry;
  final bool mine;
  final String boardTitle;
  final String? movement, subtitle;
  final VoidCallback? onTap;
  final bool showBestLabel;
  const EntryRankRow({
    super.key,
    required this.entry,
    required this.mine,
    required this.boardTitle,
    this.movement,
    this.subtitle,
    this.onTap,
    this.showBestLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final rank = entry.rank;
    final caption =
        subtitle ??
        (mine && showBestLabel ? ['我的专场最佳', ?movement].join(' · ') : null);
    return InkWell(
      onTap:
          onTap ??
          () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            isScrollControlled: true,
            constraints: BoxConstraints(
              maxWidth: 640,
              maxHeight: MediaQuery.sizeOf(context).height * .86,
            ),
            builder: (_) =>
                RankedRun(player: entry, mine: mine, ranking: '$boardTitle挑战榜'),
          ),
      child: Container(
        constraints: BoxConstraints(minHeight: showBestLabel ? 44 : 53),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: mine ? const Color(0xff322832) : null,
          border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: .08)),
            left: BorderSide(width: 2, color: mine ? gold : Colors.transparent),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  rank.toString().padLeft(2, '0'),
                  style: gameNumberType.copyWith(
                    fontSize: 21,
                    color: mine || rank == 1 ? gold : muted,
                  ),
                ),
              ),
            ),
            Avatar(entry.avatar, radius: 14),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${entry.nickname}${mine ? ' · 你' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  if (caption != null)
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 90),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatScore(entry.score),
                  style: gameNumberType.copyWith(
                    fontSize: 24,
                    color: rank == 1 || mine ? gold : paper,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
