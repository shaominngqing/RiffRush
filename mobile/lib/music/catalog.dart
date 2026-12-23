import '../data/backend.dart';
import '../data/client_content.dart';
import '../data/models.dart';

abstract interface class MusicCatalog {
  Future<List<CatalogEntry>> search(
    String term,
    String kind,
    String storefront, {
    bool includeArtwork = true,
  });
  Future<CatalogDetail> detail(CatalogEntry entry);
}

Future<List<CatalogEntry>> searchAcrossStorefronts(
  MusicCatalog catalog,
  String term,
  String kind,
  ClientContent content,
) async {
  final markets = content.searchStorefronts(term);
  final entries = await catalog.search(term, kind, markets.first);
  return entries.isNotEmpty || markets.first == markets.fallback
      ? entries
      : catalog.search(term, kind, markets.fallback);
}

// Apple payloads stay on the server; pages use provider-independent domain models.
class ITunesCatalog implements MusicCatalog {
  final BackendClient backend;
  ITunesCatalog(this.backend);
  @override
  Future<List<CatalogEntry>> search(
    String term,
    String kind,
    String storefront, {
    bool includeArtwork = true,
  }) async {
    final q = Uri(
      queryParameters: {
        'term': term,
        'kind': kind,
        'storefront': storefront,
        'artwork': '$includeArtwork',
      },
    ).query;
    final result = await backend.request(
      'GET',
      '/catalog/search?$q',
      auth: false,
    );
    return (result['entries'] as List)
        .map((e) => CatalogEntry.fromJson(e as Json))
        .toList();
  }

  @override
  Future<CatalogDetail> detail(CatalogEntry entry) async =>
      CatalogDetail.fromJson(
        await backend.request(
          'POST',
          '/catalog/tracks',
          body: entry.toJson(),
          auth: entry.source == 'netease',
        ),
      );
}
