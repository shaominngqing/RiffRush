import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/board_picker.dart';
import '../widgets/motion.dart';
import '../widgets/profile.dart';
import '../widgets/ranked_run.dart';
import '../widgets/result_leaderboard.dart';
import '../widgets/theme.dart';

class GlobalRankings extends StatefulWidget {
  final AppState state;
  final bool active;
  final int classicVersion;
  final String defaultScope, defaultPeriod;
  const GlobalRankings({
    super.key,
    required this.state,
    required this.active,
    required this.classicVersion,
    required this.defaultScope,
    required this.defaultPeriod,
  });
  @override
  State<GlobalRankings> createState() => _GlobalRankingsState();
}

class _GlobalRankingsState extends State<GlobalRankings> {
  static const icons = {
    'global': StudioMark.trophy,
    'artist': StudioMark.artist,
    'album': StudioMark.album,
    'playlist': StudioMark.library,
  };
  static const pageSize = 24;
  String? chosenScope, chosenPeriod;
  CatalogEntry? entry;
  String get kind => entry?.kind ?? chosenScope ?? widget.defaultScope;
  String get period => chosenPeriod ?? widget.defaultPeriod;
  String get scope => entry?.key ?? kind;
  String get title => entry != null
      ? '${entry!.title}挑战榜'
      : kind == 'global'
      ? '综合榜'
      : '${boardKinds[kind]}汇总榜';
  int start = 0;
  final extra = <RankEntry>[];
  final myRow = GlobalKey();
  Future<Leaderboard>? locateBoard;
  bool adding = false;
  String? moreError;
  late Future<Leaderboard> board = load(0);
  Future<Leaderboard> load(int offset) => widget.state.backend.board(
    period,
    scope,
    classicVersion: widget.classicVersion,
    offset: offset,
    limit: pageSize,
  );
  void reset([int offset = 0]) {
    locateBoard = null;
    start = offset;
    extra.clear();
    moreError = null;
    adding = false;
    board = load(offset);
  }

  void change({String? nextKind, String? nextPeriod, CatalogEntry? picked}) {
    final old = (scope, period);
    setState(() {
      if (nextKind != null) {
        entry = picked;
        chosenScope = nextKind;
      }
      if (nextPeriod != null) chosenPeriod = nextPeriod;
      if (old != (scope, period)) reset();
    });
  }

  @override
  void didUpdateWidget(GlobalRankings old) {
    super.didUpdateWidget(old);
    if ((widget.active && !old.active) ||
        (chosenScope == null && old.defaultScope != widget.defaultScope) ||
        (chosenPeriod == null && old.defaultPeriod != widget.defaultPeriod) ||
        old.classicVersion != widget.classicVersion) {
      reset();
    }
  }

  Future<void> refresh() async {
    setState(reset);
    await board.then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> more(List<RankEntry> rows) async {
    final current = board;
    setState(() {
      adding = true;
      moreError = null;
    });
    try {
      final next = await load(start + rows.length);
      if (mounted && current == board) {
        setState(() {
          final seen = rows.map((row) => row.uid).toSet();
          // A live board may shift between pages when another run finishes.
          if (next.entries.isEmpty ||
              next.entries.any((row) => seen.contains(row.uid))) {
            reset();
            return;
          }
          extra.addAll(next.entries);
          adding = false;
        });
      }
    } catch (_) {
      if (mounted && current == board) {
        setState(() {
          adding = false;
          moreError = '读取失败，点击重试';
        });
      }
    }
  }

  void locate(RankEntry me, List<RankEntry> rows) {
    if (rows.any((e) => e.uid == me.uid)) {
      scrollToMine();
      return;
    }
    setState(() {
      reset((me.rank - 1) ~/ pageSize * pageSize);
      locateBoard = board;
    });
  }

  Future<void> scrollToMine() async {
    final target = myRow.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: .45,
        duration: RiffMotion.duration(context),
      );
    }
  }

  Future<void> pick() async {
    final selected = await showModalBottomSheet<CatalogEntry>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => BoardPicker(
        backend: widget.state.backend,
        kind: kind,
        classicVersion: widget.classicVersion,
        selectedKey: entry?.key,
      ),
    );
    if (mounted && selected != null) {
      change(nextKind: selected.kind, picked: selected);
    }
  }

  Future<void> details(RankEntry row, bool own) async {
    final key = row.scope?.split(':');
    final jump =
        entry == null &&
        row.setTitle != null &&
        key?.length == 4 &&
        boardKinds.containsKey(key![2]);
    final open = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      builder: (sheet) => RankedRun(
        player: row,
        mine: own,
        ranking: '$title · ${boardPeriods[period]}',
        onOpenSet: jump ? () => Navigator.pop(sheet, true) : null,
      ),
    );
    if (mounted && open == true) {
      final s = key!;
      change(
        nextKind: s[2],
        picked: CatalogEntry(
          source: s[0],
          storefront: s[1],
          kind: s[2],
          id: s[3],
          title: row.setTitle!,
        ),
      );
    }
  }

  void rules() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('排名规则', style: sectionTitle)),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(sheet),
                icon: const StudioIcon(StudioMark.close, size: 15),
              ),
            ],
          ),
          const Text(
            '综合榜收录十题经典抢答。歌手、专辑、歌单各有汇总榜，专辑榜也收录短专辑。\n\n今日从 UTC+8 零点开始，本周从周一 0 点开始。每位玩家只占一个名次。\n\n同分时用时更短者优先，用时相同则先完成者优先。',
            style: TextStyle(height: 1.6, color: muted),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Brand(size: 17),
                  TextButton(
                    onPressed: rules,
                    child: const Text(
                      '排名规则 ⓘ',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/charts/turntable.webp',
                    fit: BoxFit.cover,
                    alignment: const Alignment(1, .12),
                    excludeFromSemantics: true,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          StudioIcon(StudioMark.bolt, size: 14, color: pink),
                          SizedBox(width: 4),
                          Text(
                            '经典抢答',
                            style: TextStyle(
                              color: lilac,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const Text('排行榜', style: coverTitle),
                      const SizedBox(height: 4),
                      const Text(
                        '每位玩家取所选范围内的最佳单局',
                        style: TextStyle(
                          color: paper,
                          fontSize: 12,
                          shadows: [Shadow(color: Colors.black, blurRadius: 4)],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  Stack(
                    children: [
                      Row(
                        children: [
                          for (final pair in boardKinds.entries)
                            Expanded(
                              child: Semantics(
                                selected: pair.key == kind,
                                child: TextButton(
                                  onPressed: () => change(nextKind: pair.key),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      StudioIcon(
                                        icons[pair.key]!,
                                        size: 15,
                                        color: kind == pair.key ? pink : muted,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          pair.value,
                                          style: TextStyle(
                                            color: kind == pair.key
                                                ? paper
                                                : muted,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: AnimatedAlign(
                          duration: RiffMotion.duration(
                            context,
                            const Duration(milliseconds: 340),
                          ),
                          curve: RiffMotion.gameSpring,
                          alignment: Alignment(
                            -1 + 2 * boardKinds.keys.toList().indexOf(kind) / 3,
                            0,
                          ),
                          child: FractionallySizedBox(
                            widthFactor: .25,
                            child: Center(
                              child: Container(
                                height: 3,
                                width: 36,
                                decoration: BoxDecoration(
                                  color: pink,
                                  borderRadius: BorderRadius.circular(4),
                                  boxShadow: [
                                    BoxShadow(
                                      color: pink.withValues(alpha: .45),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(
                    builder: (_, box) {
                      final large =
                          MediaQuery.textScalerOf(context).scale(14) > 19;
                      final times = StudioSegmented<String>(
                        options: boardPeriods,
                        selected: period,
                        onChanged: (v) => change(nextPeriod: v),
                      );
                      final chooser = DecoratedBox(
                        decoration: BoxDecoration(
                          color: panel,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: entry == null ? surfaceEdge : lilac,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: TextButton.icon(
                                onPressed: pick,
                                icon: const StudioIcon(
                                  StudioMark.search,
                                  size: 14,
                                ),
                                label: Text(
                                  entry?.title ?? '找专场',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (entry != null)
                              IconButton(
                                tooltip: '清除专场筛选',
                                onPressed: () => change(nextKind: kind),
                                icon: const StudioIcon(
                                  StudioMark.close,
                                  size: 13,
                                ),
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 40,
                                ),
                                padding: EdgeInsets.zero,
                              ),
                          ],
                        ),
                      );
                      return large
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [times, chooser],
                            )
                          : Row(
                              children: [
                                Expanded(flex: 3, child: times),
                                const SizedBox(width: 8),
                                Flexible(
                                  flex: 2,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: chooser,
                                  ),
                                ),
                              ],
                            );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: FutureBuilder<Leaderboard>(
                key: ObjectKey(board),
                future: board,
                builder: (_, snap) {
                  if (snap.hasError) {
                    return EmptyState(
                      title: '榜单加载失败',
                      subtitle: '请检查连接后重试。',
                      retry: refresh,
                    );
                  }
                  if (!snap.hasData) {
                    return const SizedBox(
                      height: 208,
                      child: Center(child: RiffWait(label: '正在读取榜单')),
                    );
                  }
                  final data = snap.requireData,
                      mine = data.mine,
                      rows = [...data.entries, ...extra];
                  if (locateBoard == board) {
                    final current = board;
                    locateBoard = null;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && current == board) scrollToMine();
                    });
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MyRank(
                        mine: mine,
                        avatar: widget.state.avatar,
                        onDetails: mine == null
                            ? null
                            : () => details(mine, true),
                        onLocate: mine == null
                            ? null
                            : () => locate(mine, rows),
                        onProfile: () async {
                          await editProfile(context, widget.state);
                          if (mounted) await refresh();
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: Text(title, style: sectionTitle)),
                          Text(
                            '${boardPeriods[period]} · ${data.total} 人',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (rows.isEmpty)
                        StudioSurface(
                          child: Column(
                            children: [
                              const StudioIcon(StudioMark.trophy, color: gold),
                              const SizedBox(height: 8),
                              const Text('这个范围还没有成绩'),
                              TextButton(
                                onPressed: period == 'all'
                                    ? pick
                                    : () => change(nextPeriod: 'all'),
                                child: Text(
                                  period == 'all' ? '选择其他专场' : '查看全部时间',
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        if (start > 0)
                          TextButton(
                            onPressed: () => setState(
                              () => reset((start - pageSize).clamp(0, start)),
                            ),
                            child: const Text('上一页'),
                          ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: ColoredBox(
                            color: panel,
                            child: Column(
                              children: [
                                const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        '名次',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          '玩家',
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '最佳成绩',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                for (final (i, r) in rows.indexed)
                                  _record(r, mine, i),
                              ],
                            ),
                          ),
                        ),
                        if (start + rows.length < data.total)
                          TextButton(
                            onPressed: adding ? null : () => more(rows),
                            child: Text(
                              moreError ?? (adding ? '正在读取…' : '查看更多名次'),
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Widget _record(RankEntry row, RankEntry? me, int index) {
    final own = row.uid == me?.uid;
    final tile = EntryRankRow(
      key: own ? myRow : ValueKey(row.uid),
      entry: row,
      mine: own,
      boardTitle: title,
      subtitle: entry == null ? row.setTitle : null,
      showBestLabel: false,
      onTap: () => details(row, own),
    );
    return index < 6
        ? MotionEntrance(delayMs: index * 24, offsetY: 8, child: tile)
        : tile;
  }
}

class _MyRank extends StatelessWidget {
  final RankEntry? mine;
  final int avatar;
  final VoidCallback? onDetails, onLocate;
  final VoidCallback onProfile;
  const _MyRank({
    required this.mine,
    required this.avatar,
    required this.onDetails,
    required this.onLocate,
    required this.onProfile,
  });
  @override
  Widget build(BuildContext context) {
    final me = mine;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          StudioSurface(
            radius: 16,
            borderColor: const Color(0xff66513d),
            gradient: const LinearGradient(
              colors: [Color(0xff352530), Color(0xff29202a)],
            ),
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: onDetails,
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: onProfile,
                                  child: Tooltip(
                                    message: '修改玩家资料',
                                    child: Avatar(
                                      me?.avatar ?? avatar,
                                      radius: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                const Flexible(
                                  child: Text(
                                    '我的排名',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (me == null)
                              const Text('暂未上榜', style: sectionTitle)
                            else
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(text: '第 '),
                                    TextSpan(
                                      text: '${me.rank}',
                                      style: gameNumberType.copyWith(
                                        color: gold,
                                        fontSize: 32,
                                      ),
                                    ),
                                    const TextSpan(text: ' 名'),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (me != null)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  formatScore(me.score),
                                  style: gameNumberType.copyWith(
                                    color: gold,
                                    fontSize: 33,
                                  ),
                                ),
                              ),
                              const Text(
                                '本榜个人最佳',
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (me == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 7),
                    child: Text(
                      '你在当前范围内还没有成绩。',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  )
                else ...[
                  const Divider(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          me.setTitle ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: onLocate,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(72, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          '定位到我',
                          style: TextStyle(color: gold, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!MediaQuery.disableAnimationsOf(context))
            Positioned.fill(
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: -1.0, end: 1.0),
                  duration: const Duration(milliseconds: 560),
                  curve: Curves.easeOutCubic,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(-1, -.3),
                        end: Alignment(1, .3),
                        colors: [
                          Colors.transparent,
                          Color(0x19ffcc77),
                          Colors.transparent,
                        ],
                        stops: [.25, .5, .75],
                      ),
                    ),
                  ),
                  builder: (_, x, child) => FractionalTranslation(
                    translation: Offset(x, 0),
                    child: child,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
