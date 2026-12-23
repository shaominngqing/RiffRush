import 'dart:math';

import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../music/catalog.dart' show searchAcrossStorefronts;
import '../widgets/motion.dart';
import '../widgets/theme.dart';
import '../widgets/list_wait.dart';
import '../widgets/discovery_search.dart';
import 'catalog.dart';

class ArtistDiscoveryScreen extends StatefulWidget {
  final AppState state;
  final int revision;
  final String initialRegion;
  const ArtistDiscoveryScreen({
    super.key,
    required this.state,
    this.initialRegion = 'CN',
    this.revision = 0,
  });

  @override
  State<ArtistDiscoveryScreen> createState() => _ArtistDiscoveryScreenState();
}

typedef ArtistSections = ({
  List<CatalogEntry> featured,
  List<CatalogEntry> popular,
  List<({String code, String name})> regions,
  String source,
  String? notice,
});

Future<ArtistSections> loadArtistSections(AppState state, String region) async {
  final response = await state.backend.request(
    'GET',
    '/catalog/artists/discover?storefront=$region',
    auth: false,
  );
  List<CatalogEntry> read(String key) => (response[key] as List)
      .map((e) => CatalogEntry.fromJson(e as Json))
      .toList();
  return (
    featured: read('featured'),
    popular: read('popular'),
    regions: [
      for (final row in response['regions'] as List? ?? const [])
        (code: row['code'] as String, name: row['name'] as String),
    ],
    source: response['sourceLabel'] as String? ?? '',
    notice: response['notice'] as String?,
  );
}

class _ArtistDiscoveryScreenState extends State<ArtistDiscoveryScreen> {
  String term = '';
  String? regionChoice;
  String get region => regionChoice ?? widget.initialRegion;
  bool regional = false;
  late Future<ArtistSections> discovery = loadArtistSections(
    widget.state,
    region,
  );
  Future<List<CatalogEntry>>? results;

  @override
  void didUpdateWidget(ArtistDiscoveryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision ||
        (oldWidget.initialRegion != widget.initialRegion &&
            regionChoice == null)) {
      discovery = loadArtistSections(widget.state, region);
    }
  }

  void search(String value) => setState(() {
    results = regional
        ? widget.state.catalog.search(value, 'artist', region)
        : searchAcrossStorefronts(
            widget.state.catalog,
            value,
            'artist',
            widget.state.content,
          );
  });

  void open(CatalogEntry artist) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CatalogDetailScreen(state: widget.state, entry: artist),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ArtistSections>(
    future: discovery,
    builder: (context, discovered) => FutureBuilder<List<CatalogEntry>>(
      future: results,
      builder: (context, found) {
        final searching = term.isNotEmpty;
        final pending = searching
            ? results == null || found.connectionState != ConnectionState.done
            : discovered.connectionState != ConnectionState.done;
        final error = searching ? found.hasError : discovered.hasError;
        final entries = searching
            ? found.data
                      ?.take(widget.state.content.searchResultLimit)
                      .toList() ??
                  <CatalogEntry>[]
            : (regional
                      ? discovered.data?.popular
                      : discovered.data?.featured) ??
                  <CatalogEntry>[];
        final header = <Widget>[
          DiscoverySearch(
            hint: '搜索歌手',
            onEdit: (value) => setState(() {
              term = value;
              results = null;
            }),
            onSearch: search,
          ),
          const SizedBox(height: 12),
          if (!searching)
            StudioSegmented<bool>(
              options: const {false: '精选歌手', true: '地区热门'},
              selected: regional,
              onChanged: (value) => setState(() => regional = value),
            ),
          if (!searching && regional)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      discovered.data?.notice ?? discovered.data?.source ?? '',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (discovered.data?.regions.isNotEmpty == true)
                    DropdownButton<String>(
                      value:
                          discovered.data!.regions.any((r) => r.code == region)
                          ? region
                          : null,
                      icon: const RotatedBox(
                        quarterTurns: 1,
                        child: StudioIcon(
                          StudioMark.next,
                          size: 18,
                          color: muted,
                        ),
                      ),
                      underline: const SizedBox.shrink(),
                      dropdownColor: panelRaised,
                      items: [
                        for (final r in discovered.data!.regions)
                          DropdownMenuItem(value: r.code, child: Text(r.name)),
                      ],
                      onChanged: (value) {
                        if (value == null || value == region) return;
                        setState(() {
                          regionChoice = value;
                          discovery = loadArtistSections(widget.state, region);
                        });
                      },
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  searching ? '搜索结果' : '选一位歌手开场',
                  style: sectionTitle,
                ),
              ),
              if (!pending && !error && entries.isNotEmpty)
                TextButton.icon(
                  onPressed: () =>
                      open(entries[Random().nextInt(entries.length)]),
                  style: TextButton.styleFrom(
                    backgroundColor: panelRaised,
                    foregroundColor: gold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  icon: const StudioIcon(
                    StudioMark.shuffle,
                    size: 19,
                    color: gold,
                  ),
                  label: const Text(
                    '随机选一位',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ];
        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              sliver: SliverList.list(children: header),
            ),
            if (pending)
              SliverFillRemaining(
                hasScrollBody: false,
                child: ListWait(searching ? '正在搜索歌手…' : '正在读取歌手…'),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                sliver: SliverToBoxAdapter(
                  child: error
                      ? EmptyState(
                          title: searching ? '歌手搜索暂时无法连接' : '暂时无法加载歌手',
                          subtitle: '请检查网络后重试。',
                          retry: searching
                              ? () => search(term)
                              : () => setState(() {
                                  discovery = loadArtistSections(
                                    widget.state,
                                    region,
                                  );
                                }),
                        )
                      : entries.isEmpty
                      ? EmptyState(
                          title: searching ? '没有找到这位歌手' : '暂无歌手',
                          subtitle: searching ? '试试歌手的其他名字。' : '可以直接输入歌手名字搜索。',
                        )
                      : ListenableBuilder(
                          listenable: widget.state,
                          builder: (_, _) => LayoutBuilder(
                            builder: (_, bounds) {
                              final scale = MediaQuery.textScalerOf(context);
                              final columns =
                                  ((bounds.maxWidth + 14) /
                                          max(260, scale.scale(210)))
                                      .floor()
                                      .clamp(1, 3);
                              final width =
                                  (bounds.maxWidth - (columns - 1) * 14) /
                                  columns;
                              return Wrap(
                                spacing: 14,
                                runSpacing: 10,
                                children: [
                                  for (final artist in entries)
                                    SizedBox(
                                      width: width,
                                      child: StudioSurface(
                                        radius: 18,
                                        child: ListTile(
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                          ),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 4,
                                              ),
                                          leading: Artwork(
                                            url: artist.artwork,
                                            size: 50,
                                          ),
                                          title: Text(
                                            artist.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          onTap: () => open(artist),
                                          trailing: IconButton(
                                            tooltip:
                                                widget.state.isFavorite(artist)
                                                ? '取消收藏 ${artist.title}'
                                                : '收藏 ${artist.title}',
                                            onPressed: () =>
                                                widget.state.favorite(artist),
                                            icon: AnimatedScale(
                                              scale:
                                                  widget.state.isFavorite(
                                                    artist,
                                                  )
                                                  ? 1.12
                                                  : 1.0,
                                              duration: RiffMotion.duration(
                                                context,
                                                RiffMotion.quick,
                                              ),
                                              curve: RiffMotion.snappy,
                                              child: StudioIcon(
                                                widget.state.isFavorite(artist)
                                                    ? StudioMark.loved
                                                    : StudioMark.love,
                                                color:
                                                    widget.state.isFavorite(
                                                      artist,
                                                    )
                                                    ? pink
                                                    : muted,
                                                size: 23,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
