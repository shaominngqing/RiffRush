import 'dart:math';

import 'package:flutter/material.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../music/catalog.dart' show searchAcrossStorefronts;
import '../widgets/discovery_search.dart';
import '../widgets/theme.dart';
import '../widgets/list_wait.dart';
import 'catalog.dart';

class AlbumDiscoveryScreen extends StatefulWidget {
  final AppState state;
  final int revision;
  const AlbumDiscoveryScreen({
    super.key,
    required this.state,
    this.revision = 0,
  });

  @override
  State<AlbumDiscoveryScreen> createState() => _AlbumDiscoveryScreenState();
}

typedef _Albums = ({List<CatalogEntry> entries, String? source});

class _AlbumDiscoveryScreenState extends State<AlbumDiscoveryScreen> {
  String term = '';
  late Future<_Albums> featured = load();
  Future<_Albums>? results;

  @override
  void didUpdateWidget(AlbumDiscoveryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) featured = load();
  }

  Future<_Albums> load() async {
    final data = await widget.state.backend.request(
      'GET',
      '/catalog/albums/discover',
      auth: false,
    );
    return (
      entries: [
        for (final row in data['entries'] as List)
          CatalogEntry.fromJson(row as Json),
      ],
      source: (data['notice'] ?? data['sourceLabel']) as String?,
    );
  }

  Future<_Albums> searchAlbums(String value) async {
    final entries = await searchAcrossStorefronts(
      widget.state.catalog,
      value,
      'album',
      widget.state.content,
    );
    return (
      entries: entries.take(widget.state.content.searchResultLimit).toList(),
      source: null,
    );
  }

  void search(String value) => setState(() {
    results = searchAlbums(value);
  });

  void open(CatalogEntry album) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => CatalogDetailScreen(state: widget.state, entry: album),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final searching = term.isNotEmpty;
    final scale = MediaQuery.textScalerOf(context);
    return FutureBuilder<_Albums>(
      future: searching ? results : featured,
      builder: (context, snapshot) {
        final loaded = snapshot.connectionState == ConnectionState.done;
        final entries = snapshot.data?.entries ?? const <CatalogEntry>[];
        final source = snapshot.data?.source;
        return LayoutBuilder(
          builder: (context, bounds) {
            const spacing = 14.0;
            const side = 20.0;
            final minWidth = max(130.0, scale.scale(104));
            final columns =
                ((bounds.maxWidth - side * 2 + spacing) / (minWidth + spacing))
                    .floor()
                    .clamp(1, 5);
            final size =
                (bounds.maxWidth - side * 2 - (columns - 1) * spacing) /
                columns;
            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(side, 10, side, 14),
                  sliver: SliverList.list(
                    children: [
                      DiscoverySearch(
                        hint: '搜索专辑',
                        onEdit: (value) => setState(() {
                          term = value;
                          results = null;
                        }),
                        onSearch: search,
                      ),
                      const SizedBox(height: 18),
                      Text(searching ? '搜索结果' : '经典专辑', style: sectionTitle),
                      if (!searching &&
                          loaded &&
                          source != null &&
                          source.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            source,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!loaded)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: ListWait(searching ? '正在搜索专辑…' : '正在读取专辑…'),
                  )
                else if (snapshot.hasError)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      title: searching ? '专辑搜索暂时无法连接' : '暂时无法加载经典专辑',
                      subtitle: '请检查网络后重试。',
                      retry: searching
                          ? () => search(term)
                          : () => setState(() {
                              featured = load();
                            }),
                    ),
                  )
                else if (entries.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyState(
                      title: searching ? '没有找到这张专辑' : '暂无经典专辑',
                      subtitle: '可以试试其他专辑名或歌手名。',
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(side, 0, side, 24),
                    sliver: SliverGrid.builder(
                      itemCount: entries.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: 14,
                        mainAxisExtent:
                            size +
                            12 +
                            scale.scale(16) * 1.25 * 2 +
                            4 +
                            scale.scale(13) * 1.3,
                      ),
                      itemBuilder: (context, index) {
                        final album = entries[index];
                        return Semantics(
                          button: true,
                          child: InkWell(
                            onTap: () => open(album),
                            borderRadius: BorderRadius.circular(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: .1),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: .35,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 5),
                                      ),
                                    ],
                                  ),
                                  child: Artwork(
                                    url: album.artwork,
                                    size: size,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  album.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  album.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12.5,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
