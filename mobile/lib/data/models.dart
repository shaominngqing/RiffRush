typedef Json = Map<String, dynamic>;

class CatalogEntry {
  final String source, id, kind, storefront, title, subtitle;
  final String? artwork;
  final int? playableCount;
  final String? sourceLabel;
  final List<String> artists;
  final List<String> tags;
  final List<({String name, String artwork})> artistPortraits;
  const CatalogEntry({
    this.source = 'itunes',
    required this.id,
    this.kind = 'artist',
    this.storefront = 'HK',
    required this.title,
    this.subtitle = '歌手专场',
    this.artwork,
    this.playableCount,
    this.sourceLabel,
    this.artists = const [],
    this.tags = const [],
    this.artistPortraits = const [],
  });
  factory CatalogEntry.fromJson(Json j) => CatalogEntry(
    source: j['source'] as String,
    id: j['id'] as String,
    kind: j['kind'] as String,
    storefront: j['storefront'] as String,
    title: j['title'] as String,
    subtitle: j['subtitle'] as String,
    artwork: j['artwork'] as String?,
    playableCount: j['playableCount'] as int?,
    sourceLabel: j['sourceLabel'] as String?,
    artists: (j['artists'] as List? ?? const []).cast<String>(),
    tags: (j['tags'] as List? ?? const []).cast<String>(),
    artistPortraits: [
      for (final portrait in j['artistPortraits'] as List? ?? const [])
        (
          name: portrait['name'] as String,
          artwork: portrait['artwork'] as String,
        ),
    ],
  );
  Json toJson() => {
    'source': source,
    'id': id,
    'kind': kind,
    'storefront': storefront,
    'title': title,
    'subtitle': subtitle,
    if (artwork != null) 'artwork': artwork,
    if (playableCount != null) 'playableCount': playableCount,
    if (sourceLabel != null) 'sourceLabel': sourceLabel,
    if (artists.isNotEmpty) 'artists': artists,
    if (tags.isNotEmpty) 'tags': tags,
    if (artistPortraits.isNotEmpty)
      'artistPortraits': [
        for (final p in artistPortraits) {'name': p.name, 'artwork': p.artwork},
      ],
  };
  String get key => '$source:$storefront:$kind:$id';
}

class Track {
  final String id, title, artist, artwork, previewUrl;
  Track.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      artist = j['artist'] as String,
      artwork = j['artwork'] as String,
      previewUrl = j['previewUrl'] as String;
}

class CatalogDetail {
  final CatalogEntry entry;
  final List<Track> tracks;
  final String? notice;
  final CatalogEntry? artist;
  CatalogDetail.fromJson(Json j)
    : notice = j['notice'] as String?,
      artist = j['artist'] == null
          ? null
          : CatalogEntry.fromJson(j['artist'] as Json),
      entry = CatalogEntry.fromJson(j['entry'] as Json),
      tracks = (j['tracks'] as List)
          .map((e) => Track.fromJson(e as Json))
          .toList();
}

class Guest {
  final String uid, nickname;
  final int avatar;
  const Guest(this.uid, this.nickname, this.avatar);
  factory Guest.fromJson(Json j) =>
      Guest(j['uid'] as String, j['nickname'] as String, j['avatar'] as int);
}

typedef RoundAward = ({int elapsed, double base, int combo, int perfect});

class Player extends Guest {
  final bool ready, loaded, answered;
  final double? score;
  final int? correct, choice, streak;
  final RoundAward? award;
  final int elapsed, correctElapsed;
  Player.fromJson(Json j)
    : ready = j['ready'] as bool,
      loaded = j['loaded'] as bool,
      answered = j['answered'] as bool,
      score = (j['score'] as num?)?.toDouble(),
      streak = j['streak'] as int?,
      award = switch (j['award']) {
        {
          'elapsed': int ms,
          'base': num base,
          'combo': int combo,
          'perfect': int perfect,
        } =>
          (elapsed: ms, base: base.toDouble(), combo: combo, perfect: perfect),
        _ => null,
      },
      correct = j['correct'] as int?,
      choice = j['choice'] as int?,
      elapsed = j['elapsed'] as int,
      correctElapsed = j['correctElapsed'] as int? ?? 0,
      super(j['uid'] as String, j['nickname'] as String, j['avatar'] as int);
}

class Question {
  final String source, previewUrl;
  final List<String> options;
  final List<String>? optionArtwork, optionArtists;
  final int? correct, answerKey;
  final Track? track;
  Question.fromJson(Json j)
    : answerKey = j['answerKey'] as int?,
      source = j['source'] as String,
      previewUrl = j['previewUrl'] as String,
      options = (j['options'] as List).cast<String>(),
      optionArtwork = (j['optionArtwork'] as List?)?.cast<String>(),
      optionArtists = (j['optionArtists'] as List?)?.cast<String>(),
      correct = j['correct'] as int?,
      track = j['track'] == null ? null : Track.fromJson(j['track'] as Json);
}

enum GameMode { classic, snippet }

class RunStanding {
  final double? previousScore;
  final int? previousRank;
  final int rank, opponents, beaten;
  final bool personalBest;
  RunStanding.fromJson(Json j)
    : previousScore = (j['previousScore'] as num?)?.toDouble(),
      previousRank = j['previousRank'] as int?,
      rank = j['rank'] as int,
      opponents = j['opponents'] as int,
      beaten = j['beaten'] as int,
      personalBest = j['personalBest'] as bool;
  String comparison(String title, double score) {
    final best = previousScore;
    if (best == null) return '首次登上$title挑战榜，第 $rank 名';
    final delta = score - best;
    if (delta > 0) return '刷新专场个人最佳，提升 ${delta.toStringAsFixed(1)} 分';
    if (delta == 0) return personalBest ? '追平个人最佳，用时更短' : '追平专场个人最佳';
    return '距我的专场最佳还差 ${(-delta).toStringAsFixed(1)} 分';
  }

  String get peers => opponents < 10
      ? '本专场已有 ${opponents + 1} 人上榜'
      : '$opponents 位对手中，本次超过 $beaten 人的专场最佳';
  String? get movement =>
      personalBest && previousRank != null && previousRank! > rank
      ? '上升 ${previousRank! - rank} 名'
      : null;
}

class GameSnapshot {
  final GameMode mode;
  final RunStanding? standing;
  final int? audioRevision;
  final bool sharedClips;
  final int clipSeconds, classicVersion;
  String? get rankingScope {
    if (mode == GameMode.snippet) return null;
    return entry.kind == 'playlist' && audio.length != 10 ? null : entry.key;
  }

  String get rulesKey => mode == GameMode.snippet
      ? 'snippet-v1-$clipSeconds'
      : 'classic-v$classicVersion';
  final String id, host, phase;
  final String? code, message;
  final CatalogEntry entry;
  final int index, startsAt, deadline, serverNow;
  final bool persisted, saveError;
  final List<Player> players;
  final List<String> audio;
  final List<Player>? results;
  final List<RankedRound> rounds;
  final Question? question;
  GameSnapshot.fromJson(Json j)
    : standing = j['standing'] == null
          ? null
          : RunStanding.fromJson(j['standing'] as Json),
      audioRevision = j['audioRevision'] as int?,
      sharedClips = j['sharedClips'] == true,
      classicVersion = j['classicVersion'] as int? ?? 2,
      mode = GameMode.values.byName(j['mode'] as String? ?? 'classic'),
      clipSeconds = j['clipSeconds'] as int? ?? 10,
      id = j['id'] as String,
      host = j['host'] as String,
      phase = j['phase'] as String,
      code = j['code'] as String?,
      message = j['message'] as String?,
      entry = CatalogEntry.fromJson(j['entry'] as Json),
      index = j['index'] as int,
      startsAt = j['startsAt'] as int,
      deadline = j['deadline'] as int,
      serverNow = j['serverNow'] as int,
      persisted = j['persisted'] as bool,
      saveError = j['saveError'] as bool,
      audio = (j['audio'] as List)
          .map((e) => (e as Json)['url'] as String)
          .toList(),
      players = (j['players'] as List)
          .map((e) => Player.fromJson(e as Json))
          .toList(),
      results = (j['results'] as List?)
          ?.map((e) => Player.fromJson(e as Json))
          .toList(),
      rounds = _rounds(j),
      question = j['question'] == null
          ? null
          : Question.fromJson(j['question'] as Json);
}

enum RoundOutcome { hit, miss, timeout, skip }

typedef RankedRound = ({String title, RoundOutcome outcome, int elapsed});

List<RankedRound> _rounds(Json json) => [
  for (final r in (json['rounds'] as List?)?.cast<Json>() ?? <Json>[])
    (
      title: r['title'] as String,
      outcome: RoundOutcome.values.byName(r['outcome'] as String),
      elapsed: r['elapsed'] as int,
    ),
];

class RankEntry extends Guest {
  final String? setTitle, gameId, scope;
  final int? joinedAt, gameCreatedAt, finishedAt;
  final List<RankedRound> rounds;
  final int rank, correct, questions;
  final int? elapsed;
  final double score;
  RankEntry.fromJson(Json j)
    : scope = j['scope'] as String?,
      gameId = j['gameId'] as String?,
      setTitle = j['setTitle'] as String?,
      joinedAt = j['joinedAt'] as int?,
      gameCreatedAt = j['gameCreatedAt'] as int?,
      finishedAt = j['finishedAt'] as int?,
      rounds = _rounds(j),
      elapsed = j['elapsed'] as int?,
      questions = j['questions'] as int? ?? 10,
      rank = j['rank'] as int,
      score = (j['score'] as num).toDouble(),
      correct = j['correct'] as int,
      super(j['uid'] as String, j['nickname'] as String, j['avatar'] as int);
}

class Leaderboard {
  final int total;
  final List<RankEntry> entries;
  final RankEntry? mine;
  final List<CatalogEntry> popularArtists;
  Leaderboard.fromJson(Json j)
    : total = j['total'] as int? ?? (j['entries'] as List).length,
      popularArtists = (j['popularArtists'] as List? ?? const [])
          .map((e) => CatalogEntry.fromJson(e as Json))
          .toList(),
      entries = (j['entries'] as List)
          .map((e) => RankEntry.fromJson(e as Json))
          .toList(),
      mine = j['mine'] == null ? null : RankEntry.fromJson(j['mine'] as Json);
}
