import 'package:flutter/material.dart';
import '../data/models.dart';
import '../screens/catalog.dart';
import 'game_stage.dart' show RoundMemory;
import 'theme.dart';
import 'poster_backdrop.dart';

class ResultHeader extends StatelessWidget {
  final CatalogEntry entry;
  final List<RoundMemory> rounds;
  final String summary;
  final Future<String?>? portrait;
  const ResultHeader({
    super.key,
    required this.entry,
    required this.rounds,
    required this.summary,
    this.portrait,
  });

  @override
  Widget build(BuildContext context) {
    final album = entry.kind == 'album';
    final artist = entry.kind == 'artist';
    final limit = switch (entry.kind) {
      'album' => 1,
      'artist' => 2,
      _ => 4,
    };
    final covers = <String, String>{};
    for (final round in rounds) {
      final url = round.track?.artwork;
      if (url == null || url.isEmpty) continue;
      // Both providers serve the same cover at multiple sizes and CDN hosts.
      final uri = Uri.parse(url);
      final key = switch (uri.host) {
        final host when host.endsWith('.mzstatic.com') => uri.path.replaceFirst(
          RegExp(r'/\d+x\d+bb\.[^/]+$'),
          '',
        ),
        final host when host.endsWith('.music.126.net') => uri.path,
        _ => url,
      };
      covers.putIfAbsent(key, () => url);
      if (covers.length == limit) break;
    }
    final cover = entry.artwork?.isNotEmpty == true
        ? entry.artwork
        : covers.values.firstOrNull;
    final label =
        (album || rounds.isEmpty) &&
            entry.subtitle.isNotEmpty &&
            entry.subtitle != '歌手专场'
        ? '${entry.subtitle} · $summary'
        : summary;
    if (artist) {
      return SizedBox(
        height: MediaQuery.textScalerOf(context).scale(118),
        child: Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<String?>(
              future: portrait,
              builder: (_, image) {
                final url = image.data ?? entry.artwork;
                return PosterPalette(
                  url: url,
                  builder: (edge) => PosterBackdrop(
                    url: url,
                    style: PosterStyle.result,
                    edgeColor: edge,
                  ),
                );
              },
            ),
            Positioned(
              left: 18,
              right: 0,
              top: 16,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: .55,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '歌手挑战',
                      style: TextStyle(
                        color: Color(0xffd4c6cc),
                        fontSize: 11,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 34,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                        color: paper,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (covers.isNotEmpty) ...[
                          _Sleeves(urls: covers.values.toList(), size: 24),
                          const SizedBox(width: 9),
                        ],
                        Flexible(
                          child: Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xffe4dce4),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(rounds.isEmpty ? 118 : 84),
      child: Stack(
        fit: StackFit.expand,
        children: [
          PosterPalette(
            url: cover,
            builder: (edge) => DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: album ? Alignment.topLeft : Alignment.topRight,
                  radius: 1.45,
                  colors: [Color.lerp(edge, Colors.black, .64)!, panel],
                ),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, panel],
                stops: [.48, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        album ? '专辑挑战' : '歌单挑战',
                        style: const TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: paper,
                          fontSize: 24,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (album || rounds.isEmpty) ...[
                  const SizedBox(width: 12),
                  Artwork(url: cover, size: rounds.isEmpty ? 80 : 54),
                ] else if (covers.isNotEmpty || cover != null) ...[
                  const SizedBox(width: 10),
                  _Sleeves(
                    urls: covers.isEmpty ? [cover!] : covers.values.toList(),
                    size: MediaQuery.sizeOf(context).width < 360 ? 34 : 42,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sleeves extends StatelessWidget {
  final List<String> urls;
  final double size;
  const _Sleeves({required this.urls, required this.size});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: size * (1 + .67 * (urls.length - 1)),
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (i, url) in urls.indexed)
            Positioned(
              left: size * .67 * i,
              child: Transform.rotate(
                angle: urls.length == 1 ? 0 : const [-.11, .07, -.05, .10][i],
                child: Artwork(url: url, size: size),
              ),
            ),
        ],
      ),
    ),
  );
}
