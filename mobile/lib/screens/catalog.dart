import 'dart:async';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../widgets/theme.dart';
import '../widgets/list_wait.dart';
import '../widgets/motion.dart';
import 'game.dart';
import 'leaderboard.dart';
import '../widgets/result_leaderboard.dart';
import '../widgets/result_header.dart';

class CatalogScreen extends StatefulWidget {
  final AppState state;
  final bool room;
  final String initialKind;
  final GameMode? initialMode;
  final int? initialSeconds;
  const CatalogScreen({
    super.key,
    required this.state,
    this.room = false,
    this.initialKind = 'all',
    this.initialMode,
    this.initialSeconds,
  });
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

const _kinds = {'all': '全部', 'artist': '歌手', 'album': '专辑', 'playlist': '歌单'};

class _CatalogScreenState extends State<CatalogScreen> {
  final input = TextEditingController();
  late int catalogRevision = widget.state.catalogRevision;
  late Future<Json> suggestions = loadSuggestions();
  Future<Json> loadSuggestions() => widget.state.backend.request(
    'GET',
    '/catalog/search/suggestions',
    auth: false,
  );
  late String kind = widget.initialKind;
  final groups = <String, List<CatalogEntry>>{};
  final failures = <String>{};
  int request = 0, pending = 0;
  Timer? debounce;
  (String, bool) lastEdit = ('', false);
  @override
  void initState() {
    super.initState();
    input.addListener(onEdit);
  }

  void onEdit() {
    final value = input.value;
    final edit = (value.text.trim(), !value.composing.isCollapsed);
    if (edit == lastEdit) return;
    lastEdit = edit;
    debounce?.cancel();
    request++;
    setState(() {
      groups.clear();
      failures.clear();
      pending = 0;
    });
    if (edit.$1.isNotEmpty && !edit.$2) {
      debounce = Timer(const Duration(milliseconds: 320), search);
    }
  }

  Future<void> search() async {
    debounce?.cancel();
    final term = input.text.trim();
    if (term.isEmpty) return;
    final version = ++request;
    final kinds = kind == 'all'
        ? ['artist', 'album', 'playlist', 'song']
        : [kind];
    setState(() {
      groups.clear();
      failures.clear();
      pending = kinds.length;
    });
    final markets = widget.state.content.searchStorefronts(term);
    await Future.wait(
      kinds.map((k) async {
        try {
          var region = markets.first;
          var rows = await widget.state.catalog.search(
            term,
            k,
            region,
            includeArtwork: false,
          );
          if (!mounted || version != request) return;
          if (rows.isEmpty &&
              k != 'playlist' &&
              markets.first != markets.fallback) {
            region = markets.fallback;
            rows = await widget.state.catalog.search(
              term,
              k,
              region,
              includeArtwork: false,
            );
          }
          if (!mounted || version != request) return;
          setState(() => groups[k] = rows);
          if (k == 'artist' && rows.isNotEmpty) {
            unawaited(
              widget.state.catalog.search(term, k, region).then((covers) {
                if (mounted && version == request) {
                  setState(() => groups[k] = covers);
                }
              }, onError: (Object _) {}),
            );
          }
        } catch (_) {
          if (mounted && version == request) failures.add(k);
        } finally {
          if (mounted && version == request) setState(() => pending--);
        }
      }),
    );
  }

  void select(CatalogEntry entry) {
    final term = input.text.trim();
    if (term.isNotEmpty) {
      final key = 'search_history_$kind';
      final previous = widget.state.prefs.getStringList(key) ?? [];
      unawaited(
        widget.state.prefs.setStringList(
          key,
          [term, ...previous.where((v) => v != term)].take(6).toList(),
        ),
      );
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CatalogDetailScreen(
          state: widget.state,
          entry: entry,
          room: widget.room,
          initialMode: widget.initialMode,
          initialSeconds: widget.initialSeconds,
        ),
      ),
    );
  }

  @override
  void dispose() {
    debounce?.cancel();
    input.dispose();
    super.dispose();
  }

  Widget keywords(String title, List<String> words) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title, style: sectionTitle),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final word in words)
            ActionChip(
              label: Text(word),
              onPressed: () {
                input.value = TextEditingValue(
                  text: word,
                  selection: TextSelection.collapsed(offset: word.length),
                );
                search();
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  );

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.state, builder: buildSearch);

  Widget buildSearch(BuildContext context, Widget? _) {
    if (catalogRevision != widget.state.catalogRevision) {
      catalogRevision = widget.state.catalogRevision;
      suggestions = loadSuggestions();
    }
    final content = widget.state.content;
    final featured = widget.state.placement(content.search);
    final term = input.text.trim();
    final history =
        widget.state.prefs.getStringList('search_history_$kind') ?? [];
    final recent = widget.state
        .entries('recent')
        .where((e) => kind == 'all' || kind == e.kind);
    return PageFrame(
      title: widget.room ? '为房间选专场' : '搜索专场',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: TextField(
              controller: input,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => search(),
              decoration: InputDecoration(
                hintText: kind == 'all'
                    ? content.searchHint
                    : '搜索${_kinds[kind]}',
                prefixIcon: const Padding(
                  padding: EdgeInsets.all(12),
                  child: StudioIcon(StudioMark.search, size: 24, color: muted),
                ),
                suffixIcon: term.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空搜索',
                        onPressed: input.clear,
                        icon: const StudioIcon(StudioMark.close, size: 19),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final item in _kinds.entries)
                  ChoiceChip(
                    label: Text(item.value),
                    selected: kind == item.key,
                    onSelected: (_) {
                      setState(() {
                        kind = item.key;
                      });
                      if (input.value.composing.isCollapsed) search();
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  sliver: SliverList.list(
                    children: [
                      if (term.isEmpty) ...[
                        if (history.isNotEmpty) keywords('最近搜索', history),
                        FutureBuilder<Json>(
                          future: suggestions,
                          builder: (_, snapshot) {
                            if (snapshot.hasError) {
                              return Row(
                                children: [
                                  const Expanded(
                                    child: Text('试着搜索', style: sectionTitle),
                                  ),
                                  TextButton(
                                    onPressed: () => setState(
                                      () => suggestions = loadSuggestions(),
                                    ),
                                    child: const Text('重试推荐词'),
                                  ),
                                ],
                              );
                            }
                            final words = [
                              for (final row
                                  in snapshot.data?['entries'] as List? ??
                                      const [])
                                if (row['kind'] == kind) row['term'] as String,
                            ];
                            return words.isEmpty
                                ? const SizedBox.shrink()
                                : keywords('试着搜索', words);
                          },
                        ),
                        for (final (label, items) in [
                          if (kind == 'all' || kind == 'playlist')
                            ('精选歌单', featured),
                          ('最近玩过', recent),
                        ])
                          if (items.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 16,
                                bottom: 8,
                              ),
                              child: Text(label, style: sectionTitle),
                            ),
                            for (final e in items)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: StudioSurface(
                                  radius: 16,
                                  child: ListTile(
                                    leading: Artwork(url: e.artwork, size: 42),
                                    title: Text(
                                      e.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    trailing: const StudioIcon(
                                      StudioMark.next,
                                      size: 17,
                                      color: muted,
                                    ),
                                    onTap: () => select(e),
                                  ),
                                ),
                              ),
                          ],
                      ] else ...[
                        for (final k in ['artist', 'album', 'playlist', 'song'])
                          if (groups[k]?.isNotEmpty == true) ...[
                            if (kind == 'all')
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 14,
                                  bottom: 8,
                                ),
                                child: Text(
                                  _kinds[k] ?? '通过歌名找歌手',
                                  style: sectionTitle,
                                ),
                              ),
                            for (final e in groups[k]!.take(
                              kind == 'all'
                                  ? content.searchGroupLimit
                                  : content.searchResultLimit,
                            ))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: StudioSurface(
                                  radius: 16,
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 2,
                                    ),
                                    leading: Artwork(url: e.artwork, size: 46),
                                    title: Text(
                                      e.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    subtitle: Text(
                                      e.kind == 'song'
                                          ? '进入 ${e.subtitle} 的歌手专场'
                                          : e.subtitle,
                                      style: const TextStyle(
                                        color: muted,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    trailing: const StudioIcon(
                                      StudioMark.next,
                                      size: 18,
                                      color: muted,
                                    ),
                                    onTap: () => select(e),
                                  ),
                                ),
                              ),
                          ],
                        if (pending == 0 && failures.isNotEmpty)
                          TextButton(
                            onPressed: search,
                            child: const Text('部分曲库未能连接，点此重试'),
                          ),
                        if (pending == 0 &&
                            failures.isEmpty &&
                            groups.isNotEmpty &&
                            groups.values.every((v) => v.isEmpty))
                          const EmptyState(
                            title: '没有找到匹配的专场',
                            subtitle: '试试其他关键词。',
                          ),
                      ],
                    ],
                  ),
                ),
                if (pending > 0)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: ListWait('正在搜索…'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

ImageProvider catalogImage(String url) => url.startsWith('asset:')
    ? AssetImage(url.substring(6))
    : NetworkImage(
        url,
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      );

class Artwork extends StatelessWidget {
  final String? url;
  final double size;
  const Artwork({super.key, this.url, this.size = 52});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .2),
    child: SizedBox(
      width: size,
      height: size,
      child: url == null || url!.isEmpty
          ? ColoredBox(
              color: panelRaised,
              child: Center(
                child: StudioIcon(
                  StudioMark.album,
                  size: size * .54,
                  color: muted,
                ),
              ),
            )
          : Image(
              image: catalogImage(url!),
              fit: BoxFit.cover,
              frameBuilder: (context, child, frame, synchronous) =>
                  AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: RiffMotion.duration(context),
                    child: child,
                  ),
              errorBuilder: (_, _, _) => ColoredBox(
                color: panelRaised,
                child: Center(
                  child: StudioIcon(
                    StudioMark.album,
                    size: size * .54,
                    color: muted,
                  ),
                ),
              ),
            ),
    ),
  );
}

Future<void> showMusicCredits(BuildContext context) async {
  final notes = await rootBundle.loadString('assets/melodies/CREDITS.txt');
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: SelectableText(notes),
    ),
  );
}

Future<void> openCatalogGame(
  BuildContext context,
  AppState state,
  CatalogEntry entry, {
  bool room = false,
  required GameMode mode,
  required int clipSeconds,
}) async {
  final game = await state.backend.create(
    entry,
    room,
    mode: mode,
    clipSeconds: clipSeconds,
  );
  await state.remember(entry);
  if (context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GameScreen(state: state, initial: game),
      ),
    );
  }
}

class CatalogDetailScreen extends StatefulWidget {
  final AppState state;
  final CatalogEntry entry;
  final CatalogDetail? initialDetail;
  final bool room;
  final GameMode? initialMode;
  final int? initialSeconds;
  const CatalogDetailScreen({
    super.key,
    required this.state,
    required this.entry,
    this.initialDetail,
    this.room = false,
    this.initialMode,
    this.initialSeconds,
  });
  @override
  State<CatalogDetailScreen> createState() => _CatalogDetailScreenState();
}

class _CatalogDetailScreenState extends State<CatalogDetailScreen> {
  CatalogDetail? detail;
  Future<Leaderboard>? entryBoard;
  late final portrait = widget.entry.kind == 'artist'
      ? widget.state.backend.artistPortrait(widget.entry)
      : null;
  Future<Leaderboard> loadBoard() =>
      widget.state.backend.board('all', detail!.entry.key, limit: 3);
  String? error;
  bool starting = false;
  GameMode? selectedMode;
  int? selectedSeconds;
  GameMode get mode =>
      selectedMode ?? widget.initialMode ?? widget.state.content.defaultMode;
  int get clipSeconds =>
      selectedSeconds ??
      widget.initialSeconds ??
      widget.state.content.clipSeconds;
  int get questionCount => detail == null
      ? 0
      : detail!.entry.kind != 'artist'
      ? detail!.tracks.length.clamp(0, 10)
      : 10;
  bool get playable =>
      detail != null &&
      detail!.tracks.length >= (detail!.entry.kind != 'artist' ? 4 : 10);
  @override
  void initState() {
    super.initState();
    detail = widget.initialDetail;
    if (detail == null) load();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final d = await widget.state.catalog.detail(widget.entry);
      if (mounted) setState(() => detail = d);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> start(bool room) async {
    setState(() => starting = true);
    try {
      await openCatalogGame(
        context,
        widget.state,
        detail!.entry,
        room: room,
        mode: mode,
        clipSeconds: clipSeconds,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) {
        setState(() {
          starting = false;
          entryBoard = null;
        });
      }
    }
  }

  Widget songRow(int index) {
    final song = detail!.tracks[index];
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: SizedBox(
        width: 28,
        child: Text(
          '${index + 1}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: muted,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        song.artist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: muted, fontSize: 12.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.state, builder: buildDetail);

  bool get fav => detail != null && widget.state.isFavorite(detail!.entry);

  Widget buildDetail(BuildContext context, Widget? _) => PageFrame(
    title: switch (widget.entry.kind) {
      'playlist' => '歌单详情',
      'artist' => '歌手详情',
      _ => '专辑详情',
    },
    actions: [
      IconButton(
        tooltip: fav ? '取消收藏' : '收藏',
        onPressed: detail == null
            ? null
            : () => widget.state.favorite(detail!.entry),
        icon: AnimatedScale(
          scale: fav ? 1.15 : 1.0,
          duration: RiffMotion.duration(context, RiffMotion.quick),
          curve: RiffMotion.snappy,
          child: StudioIcon(
            fav ? StudioMark.loved : StudioMark.love,
            color: fav ? pink : paper,
          ),
        ),
      ),
    ],
    child: MotionSwap(
      child: KeyedSubtree(
        key: ValueKey('${detail != null}-$error'),
        child: error != null
            ? Center(
                child: EmptyState(
                  title: '曲库连接有点慢',
                  subtitle: error!,
                  retry: load,
                ),
              )
            : detail == null
            ? const Center(
                child: SingleChildScrollView(child: ListWait('正在读取专场…')),
              )
            : starting
            ? const Center(
                child: SingleChildScrollView(
                  child: ListWait('正在准备中…', music: true),
                ),
              )
            : CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    sliver: SliverList.list(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: ResultHeader(
                            entry: detail!.entry,
                            rounds: const [],
                            portrait: portrait,
                            summary: playable
                                ? '${detail!.tracks.length} 首可玩 · 本局 $questionCount 题'
                                : '${detail!.tracks.length} 首可玩',
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (detail!.entry.source == 'theme') ...[
                          if (detail!.entry.artists.isNotEmpty)
                            Text(
                              '${detail!.entry.artists.take(3).join('、')}${detail!.entry.artists.length > 3 ? ' 等' : ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: sectionTitle,
                            ),
                          if (detail!.entry.sourceLabel != null)
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 4,
                                bottom: 12,
                              ),
                              child: Text(
                                detail!.entry.sourceLabel!,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                        if (detail!.entry.source == 'applemusic')
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () async {
                                final entry = detail!.entry;
                                final opened = await launchUrl(
                                  Uri.https(
                                    'music.apple.com',
                                    '/${entry.storefront.toLowerCase()}/playlist/${entry.id}',
                                  ),
                                  mode: LaunchMode.externalApplication,
                                );
                                if (!opened && context.mounted) {
                                  showError(context, '未能打开 Apple Music');
                                }
                              },
                              icon: const StudioIcon(
                                StudioMark.externalLink,
                                size: 19,
                              ),
                              label: const Text('在 Apple Music 中查看'),
                            ),
                          ),
                        if (playable) ...[
                          StudioSegmented<GameMode>(
                            options: const {
                              GameMode.classic: '经典抢答',
                              GameMode.snippet: '片段猜歌',
                            },
                            selected: mode,
                            onChanged: starting
                                ? null
                                : (value) =>
                                      setState(() => selectedMode = value),
                          ),
                          MotionSwap(
                            resize: true,
                            child: Padding(
                              key: ValueKey(mode),
                              padding: const EdgeInsets.only(top: 12),
                              child: StudioSurface(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                radius: 16,
                                child: mode == GameMode.classic
                                    ? Row(
                                        children: [
                                          const StudioIcon(
                                            StudioMark.bolt,
                                            size: 21,
                                            color: gold,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              detail!.entry.kind ==
                                                          'playlist' &&
                                                      questionCount < 10
                                                  ? '每题 10 秒 · 短歌单仅记录本局成绩'
                                                  : '每题 10 秒 · 计入本专场榜',
                                              style: const TextStyle(
                                                color: paper,
                                              ),
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                '每次听 $clipSeconds 秒',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              Expanded(
                                                child: Slider(
                                                  value: clipSeconds.toDouble(),
                                                  min: 1,
                                                  max: 10,
                                                  divisions: 9,
                                                  activeColor: mint,
                                                  label: '$clipSeconds 秒',
                                                  semanticFormatterCallback:
                                                      (v) => '${v.round()} 秒',
                                                  onChanged: starting
                                                      ? null
                                                      : (v) => setState(
                                                          () =>
                                                              selectedSeconds =
                                                                  v.round(),
                                                        ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const Text(
                                            '答题不限时，可重播或跳过。每首答对得 1000 分，仅记录本局成绩。',
                                            style: TextStyle(
                                              color: muted,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (detail!.notice != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              detail!.notice!,
                              style: const TextStyle(color: muted),
                            ),
                          ),
                        if (!playable) ...[
                          const SizedBox(height: 12),
                          Text(
                            detail!.entry.kind == 'playlist'
                                ? '至少需要 4 首歌才能开始。'
                                : detail!.entry.kind == 'album'
                                ? '这张专辑可用歌曲不足 4 首，暂时无法组成四选一。'
                                : '可用歌曲不足十首，试试其他歌手。',
                            style: const TextStyle(color: gold),
                          ),
                          if (detail!.artist != null) ...[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.pushReplacement(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CatalogDetailScreen(
                                    state: widget.state,
                                    entry: detail!.artist!,
                                    room: widget.room,
                                  ),
                                ),
                              ),
                              icon: const StudioIcon(StudioMark.artist),
                              label: Text('玩 ${detail!.artist!.title} 歌手专场'),
                            ),
                          ],
                        ],
                        if (playable)
                          Text(
                            mode == GameMode.snippet
                                ? '自由挑战，不计入排行榜。'
                                : detail!.entry.kind == 'playlist' &&
                                      questionCount != 10
                                ? '自由短局，不计入排行榜。'
                                : '经典成绩计入${detail!.entry.title}挑战榜。',
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        const SizedBox(height: 18),
                        if (playable || detail!.entry.kind != 'playlist')
                          FilledButton.icon(
                            onPressed: playable
                                ? () => start(widget.room)
                                : null,
                            icon: StudioIcon(
                              widget.room ? StudioMark.create : StudioMark.play,
                            ),
                            label: Text(
                              widget.room
                                  ? '创建这个专场的房间'
                                  : detail!.entry.kind == 'playlist'
                                  ? '开始猜'
                                  : '开始挑战',
                            ),
                          ),
                        if (!widget.room &&
                            (playable || detail!.entry.kind != 'playlist')) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: playable ? () => start(true) : null,
                            icon: const StudioIcon(
                              StudioMark.create,
                              color: gold,
                            ),
                            label: const Text('邀请朋友一起猜'),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (detail!.tracks.any(
                          (t) =>
                              t.previewUrl.startsWith('asset:assets/melodies/'),
                        ))
                          TextButton(
                            onPressed: () => showMusicCredits(context),
                            child: const Text('音乐署名'),
                          ),
                        ResultLeaderboard(
                          title: detail!.entry.title,
                          board: entryBoard ??= loadBoard(),
                          onRetry: () =>
                              setState(() => entryBoard = loadBoard()),
                          onOpen: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LeaderboardScreen(
                                  state: widget.state,
                                  entry: detail!.entry,
                                ),
                              ),
                            );
                            if (mounted) setState(() => entryBoard = null);
                          },
                        ),
                        if (playable)
                          ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            title: const Text('怎么玩'),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              8,
                              0,
                              8,
                              16,
                            ),
                            children: [
                              Text(
                                mode == GameMode.snippet
                                    ? '不限时，可重播。答对 1000 分，答错或跳过得 0 分。'
                                    : '每首 10 秒，时间分从 1000 线性降到 0。1 秒答对得 900 时间分，5 秒得 500。\n连续答对从第二首起依次加 20、30… 分，十题全对再加 200 分。答错或超时得 0 分，连击归零。',
                                style: const TextStyle(
                                  color: muted,
                                  height: 1.6,
                                ),
                              ),
                            ],
                          ),
                        if (detail!.tracks.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 14, bottom: 6),
                            child: Text('歌曲列表', style: sectionTitle),
                          ),
                      ],
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    sliver: SliverList.builder(
                      itemCount: detail!.tracks.length,
                      itemBuilder: (_, index) => songRow(index),
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}
