import 'models.dart';

/// Settings published by GET /catalog/client-config. A missing version uses the
/// built-in presentation; an empty placement from the server is intentional.
class ClientContent {
  final String homeBadge, homeTitle, homeSubtitle, homeArtwork, searchHint;
  final String defaultTab, artistRegion, chineseMarket, otherMarket;
  final GameMode defaultMode;
  final int clipSeconds, searchGroupLimit, searchResultLimit;
  final String boardScope, boardPeriod;
  final List<String> home, search;

  const ClientContent({
    this.homeBadge = 'BEAT MATCH · 听歌抢答',
    this.homeTitle = '听一段，猜歌名',
    this.homeSubtitle = '选一个专场，独自挑战或和好友一起猜。',
    this.homeArtwork = '',
    this.searchHint = '搜歌手、专辑、歌单或歌名',
    this.defaultTab = 'playlists',
    this.artistRegion = 'CN',
    this.chineseMarket = 'HK',
    this.otherMarket = 'US',
    this.defaultMode = GameMode.classic,
    this.clipSeconds = 3,
    this.searchGroupLimit = 5,
    this.searchResultLimit = 40,
    this.boardScope = 'global',
    this.boardPeriod = 'all',
    this.home = const [],
    this.search = const [],
  });

  factory ClientContent.fromJson(Json json) {
    if (json['version'] != 1) return const ClientContent();
    final s = json['settings'] as Json;
    final slots = json['placements'] as Json;
    return ClientContent(
      homeBadge: s['homeBadge'],
      homeTitle: s['homeTitle'],
      homeSubtitle: s['homeSubtitle'],
      homeArtwork: s['homeArtwork'],
      searchHint: s['searchHint'],
      defaultTab: s['defaultTab'],
      artistRegion: s['artistRegion'],
      chineseMarket: s['chineseMarket'],
      otherMarket: s['otherMarket'],
      defaultMode: GameMode.values.byName(s['defaultMode']),
      clipSeconds: s['clipSeconds'],
      boardScope: s['boardScope'],
      boardPeriod: s['boardPeriod'],
      searchGroupLimit: s['searchGroupLimit'],
      searchResultLimit: s['searchResultLimit'],
      home: List<String>.from(slots['home']),
      search: List<String>.from(slots['search']),
    );
  }

  ({String first, String fallback}) searchStorefronts(String term) =>
      RegExp(r'[\u4e00-\u9fff]').hasMatch(term)
      ? (first: chineseMarket, fallback: otherMarket)
      : (first: otherMarket, fallback: chineseMarket);
}
