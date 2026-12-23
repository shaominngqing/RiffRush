import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/models.dart';
import 'theme.dart';

class RankedRun extends StatelessWidget {
  final RankEntry player;
  final String ranking;
  final bool mine;
  final VoidCallback? onOpenSet;
  const RankedRun({
    super.key,
    required this.player,
    required this.ranking,
    required this.mine,
    this.onOpenSet,
  });

  String seconds(num ms) => '${(ms / 1000).toStringAsFixed(3)} 秒';

  String timestamp(int epoch, {bool dayOnly = false}) {
    final date = DateTime.fromMillisecondsSinceEpoch(epoch);
    String two(int n) => n.toString().padLeft(2, '0');
    final day = '${date.year}.${two(date.month)}.${two(date.day)}';
    return dayOnly
        ? day
        : '$day  ${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    final hits = p.rounds.where((r) => r.outcome == RoundOutcome.hit).toList();
    var chain = 0, longest = 0;
    for (final round in p.rounds) {
      chain = round.outcome == RoundOutcome.hit ? chain + 1 : 0;
      longest = math.max(longest, chain);
    }
    const scale = 10000;
    final ratio = p.correct / p.questions;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Avatar(
              p.avatar,
              radius: 24,
              ringColor: p.rank <= 3 ? gold : pink.withValues(alpha: .5),
            ),
            title: Text(
              '${p.nickname}${mine ? ' · 你' : ''}',
              style: sectionTitle,
            ),
            subtitle: Text(
              '$ranking第 ${p.rank} 名',
              style: const TextStyle(color: gold, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(coverRadius),
              border: Border.all(color: gold.withValues(alpha: .28)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(coverRadius - 1),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/charts/turntable.webp',
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xF5090712), Color(0x9E090712)],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            if (p.setTitle != null) p.setTitle!,
                            '经典挑战',
                          ].join(' · '),
                          style: const TextStyle(
                            color: muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: p.score.toStringAsFixed(1),
                                style: rushType.copyWith(
                                  color: gold,
                                  fontSize: 42,
                                ),
                              ),
                              const TextSpan(
                                text: ' 分',
                                style: TextStyle(color: gold, fontSize: 15),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: ratio,
                            color: mint,
                            backgroundColor: surfaceEdge,
                            minHeight: 8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '答对 ${p.correct} / ${p.questions} 首 · 命中率 ${(100 * ratio).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onOpenSet != null)
            TextButton.icon(
              onPressed: onOpenSet,
              icon: const StudioIcon(StudioMark.trophy, size: 16),
              label: Text('查看${p.setTitle}挑战榜'),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (p.rounds.isNotEmpty) ...[
                for (final metric in [
                  (
                    '最快答对',
                    hits.isEmpty
                        ? '—'
                        : seconds(hits.map((r) => r.elapsed).reduce(math.min)),
                  ),
                  (
                    '答对均时',
                    hits.isEmpty
                        ? '—'
                        : seconds(
                            hits.fold(0, (n, r) => n + r.elapsed) / hits.length,
                          ),
                  ),
                  ('最长连对', '$longest 首'),
                ])
                  StudioSurface(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    radius: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metric.$1,
                          style: const TextStyle(color: muted, fontSize: 11.5),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          metric.$2,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
          if (p.elapsed case final ms?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '总用时 ${seconds(ms)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          if (p.finishedAt != null ||
              p.gameCreatedAt != null ||
              p.joinedAt != null) ...[
            const Divider(height: 26),
            for (final event in [
              ('对局创建', p.gameCreatedAt),
              ('成绩达成', p.finishedAt),
              ('玩家加入', p.joinedAt),
            ])
              if (event.$2 case final time?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 14,
                    children: [
                      Text(event.$1, style: const TextStyle(color: muted)),
                      Text(timestamp(time, dayOnly: event.$1 == '玩家加入')),
                    ],
                  ),
                ),
          ],
          if (p.rounds.isNotEmpty) ...[
            const Divider(height: 26),
            const Text('逐题答题用时', style: sectionTitle),
            const SizedBox(height: 8),
            for (final (i, round) in p.rounds.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        (i + 1).toString().padLeft(2, '0'),
                        style: const TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            round.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: round.elapsed / scale,
                              minHeight: 7,
                              backgroundColor: surfaceEdge,
                              color: round.outcome == RoundOutcome.hit
                                  ? mint
                                  : muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          seconds(round.elapsed),
                          style: const TextStyle(
                            fontSize: 13,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          switch (round.outcome) {
                            RoundOutcome.hit => '答对',
                            RoundOutcome.miss => '答错',
                            RoundOutcome.timeout => '超时',
                            RoundOutcome.skip => '跳过',
                          },
                          style: TextStyle(
                            color: round.outcome == RoundOutcome.hit
                                ? mint
                                : muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
