import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/app_state.dart';
import '../data/backend.dart';
import '../data/models.dart';
import '../widgets/motion.dart';
import '../widgets/theme.dart';
import '../widgets/studio_navigation.dart';
import '../widgets/profile.dart';
import '../widgets/action_card.dart';
import 'catalog.dart';
import 'discovery.dart';
import 'game.dart';
import 'leaderboard.dart';

class HomeScreen extends StatefulWidget {
  final AppState state;
  const HomeScreen({super.key, required this.state});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AppLifecycleListener lifecycle;
  int tab = 0;
  bool openedDiscovery = false;
  bool openedBoard = false;

  @override
  void initState() {
    super.initState();
    state.loadProfile();
    state.refreshContent();
    lifecycle = AppLifecycleListener(onResume: state.resumeContent);
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  void selectTab(int index) {
    if (tab == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      tab = index;
      if (index == 1) openedDiscovery = true;
      if (index == 2) openedBoard = true;
    });
  }

  bool joining = false;
  AppState get state => widget.state;
  void search() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => CatalogScreen(state: state)),
  );
  void createRoom() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => CatalogScreen(state: state, room: true)),
  );
  void detail(CatalogEntry entry) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CatalogDetailScreen(state: state, entry: entry),
    ),
  );
  Future<void> resume() async {
    final id = state.activeGame;
    if (id == null) return;
    try {
      final game = await state.backend.game(id);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GameScreen(state: state, initial: game),
          ),
        );
      }
    } catch (e) {
      if (e is ApiException && (e.status == 403 || e.status == 404)) {
        await state.setActiveGame(null);
      }
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() {});
  }

  Future<void> join() async {
    var code = '';
    final value = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (_, update) => AlertDialog(
          title: const Row(
            children: [
              StudioIcon(StudioMark.join, size: 22, color: mint),
              SizedBox(width: 10),
              Text(
                '加入朋友的房间',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          content: TextField(
            onChanged: (v) => update(() => code = v),
            autofocus: true,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: rushType.copyWith(
              fontSize: 32,
              color: gold,
              letterSpacing: 6,
            ),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              hintText: '输入 6 位房间码',
              hintStyle: TextStyle(
                fontSize: 15,
                letterSpacing: 0,
                fontWeight: FontWeight.w500,
                fontStyle: FontStyle.normal,
                color: muted,
              ),
            ),
            onSubmitted: (v) {
              if (v.length == 6) Navigator.pop(c, v);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: code.length == 6 ? () => Navigator.pop(c, code) : null,
              style: FilledButton.styleFrom(
                backgroundColor: mint,
                foregroundColor: ink,
              ),
              child: const Text('加入房间'),
            ),
          ],
        ),
      ),
    );
    if (value == null) return;
    setState(() => joining = true);
    try {
      final game = await state.backend.join(value);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GameScreen(state: state, initial: game),
          ),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  void library() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .72,
      child: ListenableBuilder(
        listenable: state,
        builder: (_, _) {
          final favs = state
              .entries('favorites')
              .where((e) => e.kind != 'playlist')
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '收藏的专场',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (favs.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: panelRaised,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${favs.length} 个',
                        style: const TextStyle(
                          color: gold,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              if (favs.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: EmptyState(
                    icon: StudioMark.love,
                    title: '还没有收藏的专场',
                    subtitle: '在歌手或专辑专场点爱心，就能收藏到这里。',
                  ),
                ),
              for (final entry in favs)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: StudioSurface(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    radius: 16,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Artwork(url: entry.artwork, size: 46),
                      title: Text(
                        entry.title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        entry.subtitle,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                      trailing: const StudioIcon(
                        StudioMark.next,
                        size: 17,
                        color: muted,
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        detail(entry);
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (_, _) {
      final favorites = state
          .entries('favorites')
          .where((e) => e.kind != 'playlist')
          .toList();
      final featured = state.placement(state.content.home);
      final recent = state.entries('recent');
      return PopScope(
        canPop: tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) selectTab(0);
        },
        child: Scaffold(
          bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : StudioNavigation(selected: tab, onSelect: selectTab),
          body: StageBackdrop(
            accent: tab == 2 ? gold : pink,
            child: SafeArea(
              bottom: false,
              child: IndexedStack(
                index: tab,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Brand(
                                    key: LaunchGate.brandKeyOf(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 122,
                                child: PlayerIdentity(
                                  nickname: state.nickname,
                                  avatar: state.avatar,
                                  compact: true,
                                  onEdit: () => editProfile(context, state),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (state.activeGame != null) ...[
                            ActionCard(
                              title: '继续上一局',
                              subtitle: '回到还没听完的旋律',
                              icon: StudioMark.play,
                              accent: mint,
                              trailing: const EqualizerBars(
                                color: mint,
                                height: 16,
                              ),
                              onTap: resume,
                            ),
                            const SizedBox(height: 12),
                          ],
                          StudioCover(
                            StudioScene.home,
                            artwork: state.content.homeArtwork,
                            borderTint: pink.withValues(alpha: .28),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: mint,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const EqualizerBars(
                                        color: ink,
                                        count: 3,
                                        height: 11,
                                        barWidth: 3.5,
                                        gap: 2,
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          state.content.homeBadge,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: ink,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: .6,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  state.content.homeTitle,
                                  style: coverTitle,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  state.content.homeSubtitle,
                                  style: TextStyle(
                                    color: paper.withValues(alpha: .88),
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                FilledButton.icon(
                                  onPressed: search,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    backgroundColor: paper,
                                    foregroundColor: ink,
                                    elevation: 0,
                                  ),
                                  icon: const StudioIcon(
                                    StudioMark.search,
                                    size: 21,
                                    color: pink,
                                  ),
                                  label: Text(state.content.searchHint),
                                ),
                              ],
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.only(top: 18, bottom: 10),
                            child: Row(
                              children: [
                                Text('好友对战', style: sectionTitle),
                                SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '2–5 人同场抢答',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: ActionCard(
                                  title: '创建房间',
                                  icon: StudioMark.create,
                                  accent: pink,
                                  trailing: const SizedBox.shrink(),
                                  onTap: createRoom,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ActionCard(
                                  title: joining ? '加入中…' : '加入房间',
                                  icon: StudioMark.join,
                                  accent: mint,
                                  trailing: const SizedBox.shrink(),
                                  onTap: joining ? null : join,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ActionCard(
                            icon: StudioMark.library,
                            accent: gold,
                            title: '收藏的专场',
                            subtitle: '歌手与专辑',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (favorites.isNotEmpty)
                                  Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: gold.withValues(alpha: .16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${favorites.length}',
                                      style: const TextStyle(
                                        color: gold,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                const StudioIcon(
                                  StudioMark.next,
                                  size: 17,
                                  color: muted,
                                ),
                              ],
                            ),
                            onTap: library,
                          ),
                          for (final (title, items) in [
                            ('精选歌单', featured),
                            ('最近玩过', recent),
                          ])
                            if (items.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 20,
                                  bottom: 10,
                                ),
                                child: Text(title, style: sectionTitle),
                              ),
                              SizedBox(
                                height: 82,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (_, i) {
                                    final entry = items[i];
                                    return SizedBox(
                                      width: 224,
                                      child: StudioSurface(
                                        radius: 16,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          onTap: () => detail(entry),
                                          child: Padding(
                                            padding: const EdgeInsets.all(10),
                                            child: Row(
                                              children: [
                                                Artwork(
                                                  url: entry.artwork,
                                                  size: 56,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        entry.title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 14,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 3),
                                                      Text(
                                                        entry.subtitle,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: muted,
                                                          fontSize: 11.5,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const StudioIcon(
                                                  StudioMark.play,
                                                  size: 19,
                                                  color: gold,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                  if (openedDiscovery)
                    DiscoveryScreen(state: state)
                  else
                    const SizedBox.shrink(),
                  if (openedBoard)
                    LeaderboardScreen(
                      state: state,
                      embedded: true,
                      active: tab == 2,
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
