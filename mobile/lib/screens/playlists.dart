import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/motion.dart';
import '../widgets/theme.dart';
import '../widgets/list_wait.dart';
import 'catalog.dart';

typedef _PlaylistPage = ({List<CatalogEntry> entries, List<String> categories});

class PlaylistScreen extends StatefulWidget {
  final AppState state;
  final bool personal;
  final int revision;
  const PlaylistScreen({
    super.key,
    required this.state,
    this.personal = false,
    this.revision = 0,
  });
  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  final search = TextEditingController();
  String? category;
  late Future<_PlaylistPage> selection = fetch();

  Future<_PlaylistPage> fetch() async {
    final data = await widget.state.backend.request(
      'GET',
      widget.personal ? '/me/playlists' : '/catalog/playlists',
      auth: widget.personal,
    );
    return (
      entries: [
        for (final row in data['entries'] as List)
          CatalogEntry.fromJson(row as Json),
      ],
      categories: (data['categories'] as List? ?? const []).cast<String>(),
    );
  }

  @override
  void didUpdateWidget(PlaylistScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision ||
        widget.personal != oldWidget.personal ||
        widget.state != oldWidget.state) {
      selection = fetch();
    }
  }

  void refresh() {
    setState(() {
      selection = fetch();
    });
  }

  void open(CatalogEntry entry, {CatalogDetail? detail}) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CatalogDetailScreen(
        state: widget.state,
        entry: entry,
        initialDetail: detail,
      ),
    ),
  );

  Future<void> importPlaylist() async {
    final detail = await showModalBottomSheet<CatalogDetail>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ImportSheet(widget.state),
    );
    if (!mounted || detail == null) return;
    refresh();
    open(detail.entry, detail: detail);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (_, _) => FutureBuilder<_PlaylistPage>(
      future: selection,
      builder: (_, snapshot) {
        final mine = widget.personal;
        final loaded = snapshot.connectionState == ConnectionState.done;
        final entries = snapshot.data?.entries ?? const <CatalogEntry>[];
        final categories = snapshot.data?.categories ?? const <String>[];
        final term = search.text.trim().toLowerCase();
        final selected = categories.contains(category) ? category : null;
        final matches = mine
            ? entries
            : entries
                  .where(
                    (e) =>
                        (selected == null || e.tags.contains(selected)) &&
                        (term.isEmpty ||
                            [e.title, e.subtitle, ...e.artists, ...e.tags].any(
                              (value) => value.toLowerCase().contains(term),
                            )),
                  )
                  .toList();
        final importedKeys = {for (final e in entries) e.key};
        final favorites = mine
            ? widget.state
                  .entries('favorites')
                  .where(
                    (e) =>
                        e.kind == 'playlist' && !importedKeys.contains(e.key),
                  )
                  .toList()
            : <CatalogEntry>[];
        return CustomScrollView(
          key: PageStorageKey(
            mine ? 'personal-playlists' : 'discover-playlists',
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                categories.isEmpty ? 18 : 8,
              ),
              sliver: SliverToBoxAdapter(
                child: mine
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: importPlaylist,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 46),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                          ),
                          icon: const StudioIcon(StudioMark.create, size: 20),
                          label: const Text('导入歌单'),
                        ),
                      )
                    : TextField(
                        controller: search,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: '搜索歌单或艺人',
                          isDense: true,
                          prefixIcon: const Padding(
                            padding: EdgeInsets.all(14),
                            child: StudioIcon(
                              StudioMark.search,
                              size: 21,
                              color: muted,
                            ),
                          ),
                          suffixIcon: term.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空搜索',
                                  icon: const StudioIcon(
                                    StudioMark.close,
                                    size: 19,
                                  ),
                                  onPressed: () => setState(search.clear),
                                ),
                        ),
                      ),
              ),
            ),
            if (!mine && categories.isNotEmpty)
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Row(
                    children: [
                      for (final value in <String?>[null, ...categories])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(value ?? '全部'),
                            selected: selected == value,
                            onSelected: (_) => setState(() => category = value),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (!loaded)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: ListWait('正在读取歌单…'),
              )
            else if (snapshot.hasError)
              SliverToBoxAdapter(
                child: EmptyState(
                  title: mine ? '导入记录暂时无法加载' : '歌单广场暂时无法加载',
                  subtitle: snapshot.error.toString(),
                  retry: refresh,
                ),
              )
            else if (matches.isEmpty && favorites.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: mine ? StudioMark.library : StudioMark.search,
                  title: mine
                      ? '还没有歌单'
                      : term.isEmpty
                      ? '暂时没有主题歌单'
                      : '没有找到相关歌单',
                  subtitle: mine
                      ? '导入网易云歌单，或收藏广场里的主题。'
                      : term.isEmpty
                      ? '稍后再来看看。'
                      : '试试其他歌单名或艺人名。',
                ),
              ),
            for (final section in [
              (mine ? '我导入的' : '', matches),
              ('我收藏的', favorites),
            ])
              if (section.$2.isNotEmpty) ...[
                if (section.$1.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: Text(section.$1, style: sectionTitle),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverLayoutBuilder(
                    builder: (context, bounds) {
                      final available = bounds.crossAxisExtent;
                      final scale = MediaQuery.textScalerOf(context);
                      // Leave room for a readable title and the adjacent save button.
                      final twoCardMinimum =
                          2 * (40 + scale.scale(17) * 5) + 14;
                      final columns = available < twoCardMinimum
                          ? 1
                          : (available / 210).floor().clamp(2, 5);
                      final width = (available - 14 * (columns - 1)) / columns;
                      return SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 16,
                          mainAxisExtent:
                              width +
                              scale.scale(17) * 2.5 +
                              scale.scale(13) * 3.1 +
                              12,
                        ),
                        itemCount: section.$2.length,
                        itemBuilder: (_, i) {
                          final entry = section.$2[i];
                          return _PlaylistCard(
                            entry: entry,
                            open: () => open(entry),
                            saved: widget.state.isFavorite(entry),
                            favorite: () => widget.state.favorite(entry),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
          ],
        );
      },
    ),
  );
}

class _PlaylistCard extends StatelessWidget {
  final CatalogEntry entry;
  final bool saved;
  final VoidCallback open, favorite;
  const _PlaylistCard({
    required this.entry,
    required this.saved,
    required this.open,
    required this.favorite,
  });

  @override
  Widget build(BuildContext context) {
    final count = entry.playableCount;
    final countLabel = count == null ? null : '$count 首';
    final artists = entry.artists.take(3).join('、');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Semantics(
            container: true,
            button: true,
            label: '查看${entry.title}',
            hint: countLabel,
            onTap: open,
            excludeSemantics: true,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: .10)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: open,
                  child: entry.artwork == null
                      ? const ColoredBox(
                          color: panelRaised,
                          child: Center(
                            child: StudioIcon(StudioMark.library, color: muted),
                          ),
                        )
                      : Image(
                          image: catalogImage(entry.artwork!),
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: panelRaised,
                            child: Center(
                              child: StudioIcon(
                                StudioMark.library,
                                color: muted,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                onTap: open,
                excludeFromSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: sectionTitle.copyWith(fontSize: 16.5, height: 1.2),
                    ),
                    if (countLabel != null)
                      Text(
                        countLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: gold,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                        ),
                      ),
                    Text(
                      artists.isNotEmpty ? artists : entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: saved ? '取消收藏${entry.title}' : '收藏${entry.title}',
              onPressed: favorite,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: const EdgeInsets.all(8),
              icon: AnimatedScale(
                scale: saved ? 1.12 : 1.0,
                duration: RiffMotion.duration(context, RiffMotion.quick),
                curve: RiffMotion.snappy,
                child: StudioIcon(
                  saved ? StudioMark.loved : StudioMark.love,
                  size: 21,
                  color: saved ? pink : muted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ImportSheet extends StatefulWidget {
  final AppState state;
  const _ImportSheet(this.state);
  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  final input = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.state.backend.request(
        'POST',
        '/me/playlists/import',
        body: {'text': input.text.trim()},
      );
      if (mounted) Navigator.pop(context, CatalogDetail.fromJson(result));
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 +
          MediaQuery.viewInsetsOf(context).bottom +
          MediaQuery.viewPaddingOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('导入网易云歌单', style: sectionTitle),
        const SizedBox(height: 6),
        const Text(
          '复制网易云音乐歌单分享链接或完整文案，粘贴到下方即可识别可出题曲目。',
          style: TextStyle(color: muted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: input,
          autofocus: true,
          readOnly: busy,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) => setState(() => error = null),
          decoration: InputDecoration(
            hintText: '粘贴歌单链接或完整分享文案',
            errorText: error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: input.text.trim().isEmpty || busy ? null : submit,
          icon: busy ? const RiffWait(size: 22) : null,
          label: Text(busy ? '正在读取歌单…' : '导入到我的歌单'),
        ),
      ],
    ),
  );
}
