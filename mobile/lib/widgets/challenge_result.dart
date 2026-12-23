import 'package:flutter/material.dart';
import '../data/models.dart';
import '../screens/catalog.dart';
import 'action_card.dart';
import 'game_stage.dart';
import 'motion.dart';
import 'result_header.dart';
import 'result_leaderboard.dart';
import 'theme.dart';

class ChallengeResult extends StatelessWidget {
  final GameSnapshot game;
  final Player player;
  final String nickname;
  final int avatar;
  final double previousBest;
  final List<RoundMemory> rounds;
  final Future<Leaderboard>? board;
  final Future<String?>? portrait;
  final GlobalKey shareKey;
  final VoidCallback onEdit,
      onLeaderboard,
      onReplay,
      onShare,
      onRetrySave,
      onRetryBoard;
  const ChallengeResult({
    super.key,
    required this.game,
    required this.player,
    required this.nickname,
    required this.avatar,
    required this.previousBest,
    required this.rounds,
    required this.board,
    this.portrait,
    required this.shareKey,
    required this.onEdit,
    required this.onLeaderboard,
    required this.onReplay,
    required this.onShare,
    required this.onRetrySave,
    required this.onRetryBoard,
  });

  void recap(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .78,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 14),
            child: Text(
              '这一局的歌',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                if (rounds.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      '这次恢复的对局没有本机歌曲回顾。',
                      style: TextStyle(color: muted),
                    ),
                  ),
                for (final round in rounds)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: StudioSurface(
                      radius: 16,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        leading: Artwork(url: round.track?.artwork, size: 48),
                        title: Text(
                          round.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: round.track == null
                            ? null
                            : Text(
                                round.track!.artist,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12.5,
                                ),
                              ),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StudioIcon(
                              round.correct
                                  ? StudioMark.ready
                                  : StudioMark.miss,
                              color: round.correct
                                  ? mint
                                  : Theme.of(context).colorScheme.error,
                              size: 19,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              switch (round.outcome) {
                                RoundOutcome.hit =>
                                  '${(round.elapsed / 1000).toStringAsFixed(2)}s',
                                RoundOutcome.skip => '跳过',
                                RoundOutcome.timeout => '超时',
                                RoundOutcome.miss => '未答对',
                              },
                              style: const TextStyle(
                                fontSize: 11,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final total = game.audio.length;
    final comboBonus = game.mode == GameMode.classic && game.classicVersion == 3
        ? (total * (total + 1) ~/ 2 - 1) * 10 + (total == 10 ? 200 : 0)
        : 0;
    final room = game.code != null;
    final correct = player.correct ?? 0;
    final rate = correct / total;
    final best =
        game.rankingScope == null && (player.score ?? 0) > previousBest;
    final standing = game.standing;
    final fastest = rounds
        .where((r) => r.correct)
        .map((r) => r.elapsed)
        .fold<int?>(null, (a, b) => a == null || b < a ? b : a);
    final grade = correct == total
        ? 'Perfect!'
        : rate >= .8
        ? 'On fire!'
        : rate >= .5
        ? 'Nice run!'
        : 'Encore!';
    final caption = correct == total
        ? '全部答对，真爱粉！'
        : rate >= .8
        ? '这波，听得漂亮'
        : rate >= .5
        ? '熟悉的旋律没忘'
        : '下一局，再多听出几首';
    final artistCard = game.entry.kind == 'artist';
    final scoreCard = MotionEntrance.game(
      child: RepaintBoundary(
        key: shareKey,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: gold.withValues(alpha: .25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResultHeader(
                entry: game.entry,
                rounds: rounds,
                portrait: portrait,
                summary: room
                    ? '${game.players.length} 人对战 · 本局排名'
                    : '$correct / $total 首答对',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 3),
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '本次得分',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: MediaQuery.textScalerOf(
                        context,
                      ).scale(artistCard ? 62 : 72),
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(
                                      begin: 0,
                                      end: player.score ?? 0,
                                    ),
                                    duration: RiffMotion.duration(
                                      context,
                                      RiffMotion.gameSettle,
                                    ),
                                    curve: RiffMotion.progress,
                                    builder: (_, value, _) => Text(
                                      formatScore(value),
                                      style: gameNumberType.copyWith(
                                        fontSize: artistCard ? 60 : 64,
                                        color: gold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '满分 ${total * 1000 + comboBonus}',
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    grade,
                                    style: gameNumberType.copyWith(
                                      fontSize: 31,
                                      color: correct == total ? mint : paper,
                                    ),
                                  ),
                                  Text(
                                    caption,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                  if ((player.award?.perfect ?? 0) > 0)
                                    const Text(
                                      '十题全对 +200',
                                      style: TextStyle(
                                        color: gold,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  if (best)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Transform.rotate(
                                        angle: -.05,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: mint,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            child: Text(
                                              '专场新纪录',
                                              style: TextStyle(
                                                color: ink,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (standing != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          standing.comparison(
                            game.entry.title,
                            player.score ?? 0,
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            color: standing.personalBest ? mint : paper,
                          ),
                        ),
                      ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _Metric('${(rate * 100).round()}%', '正确率'),
                        _Metric(
                          fastest == null
                              ? '—'
                              : '${(fastest / 1000).toStringAsFixed(2)}s',
                          '最快识别',
                        ),
                        _Metric(
                          correct == 0
                              ? '—'
                              : '${(player.correctElapsed / correct / 1000).toStringAsFixed(2)}s',
                          '答对均时',
                        ),
                      ],
                    ),
                    if (standing != null) ...[
                      const Divider(height: 14),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          standing.peers,
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                      ),
                    ],
                    if (room)
                      RoomStandings(
                        players: game.results!,
                        uid: player.uid,
                        total: total,
                      ),
                    const Divider(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Tooltip(
                              message: '修改昵称与头像',
                              child: TextButton.icon(
                                onPressed: onEdit,
                                style: TextButton.styleFrom(
                                  foregroundColor: paper,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  alignment: Alignment.centerLeft,
                                ),
                                icon: Avatar(avatar, radius: 11),
                                label: Text(
                                  '$nickname · 你',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Brand(size: 14),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final review = Material(
      color: panel,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => recap(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pink.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const StudioIcon(StudioMark.disc, color: pink, size: 19),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '本局回顾',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      rounds.isEmpty
                          ? '暂无本机回顾'
                          : '${rounds.length} 首歌曲 · 答对 ${rounds.where((r) => r.correct).length} 首',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              for (final round in rounds)
                Container(
                  width: 4,
                  height: 11,
                  margin: const EdgeInsets.only(right: 2),
                  decoration: BoxDecoration(
                    color: round.correct ? mint : const Color(0xff795b70),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const SizedBox(width: 6),
              const StudioIcon(StudioMark.next, size: 14, color: muted),
            ],
          ),
        ),
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    scoreCard,
                    if (game.rankingScope != null) ...[
                      const SizedBox(height: 10),
                      MotionSwap.game(
                        resize: true,
                        child: game.persisted
                            ? ResultLeaderboard(
                                title: game.entry.title,
                                runId: game.id,
                                board: board,
                                standing: standing,
                                onOpen: onLeaderboard,
                                onRetry: onRetryBoard,
                              )
                            : ActionCard(
                                icon: game.saveError
                                    ? StudioMark.replay
                                    : StudioMark.wait,
                                title: game.saveError ? '成绩还没同步' : '正在记录战绩',
                                subtitle: game.saveError
                                    ? '点这里重新同步'
                                    : '成绩同步后显示排名',
                                onTap: game.saveError ? onRetrySave : null,
                              ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    review,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onReplay,
                      icon: const StudioIcon(StudioMark.replay),
                      label: const Text('再来一局'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 56,
                    height: 54,
                    child: IconButton.filledTonal(
                      tooltip: '分享战绩',
                      onPressed: onShare,
                      style: IconButton.styleFrom(
                        backgroundColor: panelRaised,
                        foregroundColor: paper,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: .1),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: const StudioIcon(StudioMark.share),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RoomStandings extends StatelessWidget {
  final List<Player> players;
  final String uid;
  final int total;
  const RoomStandings({
    super.key,
    required this.players,
    required this.uid,
    required this.total,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 14),
      Row(
        children: [
          const StudioIcon(StudioMark.crown, size: 22, color: gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              players.first.uid == uid
                  ? 'You win!'
                  : '${players.first.nickname} 拿下本局',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: gameNumberType.copyWith(fontSize: 28, color: gold),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      for (final (i, member) in players.indexed)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: member.uid == uid
                ? pink.withValues(alpha: .16)
                : ink.withValues(alpha: .42),
            borderRadius: BorderRadius.circular(14),
            border: member.uid == uid
                ? Border.all(color: pink.withValues(alpha: .4))
                : null,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${i + 1}',
                  style: gameNumberType.copyWith(
                    fontSize: 24,
                    color: i == 0 ? gold : muted,
                  ),
                ),
              ),
              Avatar(
                member.avatar,
                radius: 13,
                ringColor: i == 0 ? gold : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${member.nickname}${member.uid == uid ? ' · 你' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${member.correct}/$total 答对 · 均时 ${(member.correct ?? 0) == 0 ? '—' : '${(member.correctElapsed / member.correct! / 1000).toStringAsFixed(2)}s'}',
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                (member.score ?? 0).toStringAsFixed(1),
                style: gameNumberType.copyWith(
                  fontSize: 27,
                  color: i == 0 ? gold : paper,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class _Metric extends StatelessWidget {
  final String value, label;
  const _Metric(this.value, this.label);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 23,
              color: paper,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: muted, fontSize: 11)),
      ],
    ),
  );
}
