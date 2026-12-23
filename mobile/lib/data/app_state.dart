import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../music/catalog.dart';
import 'backend.dart';
import 'client_content.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  late final BackendClient backend = BackendClient(prefs);
  late final MusicCatalog catalog = ITunesCatalog(backend);
  ClientContent content = const ClientContent();
  Map<String, CatalogEntry> _playlists = {};
  List<CatalogEntry> placement(List<String> ids) => [
    for (final id in ids) ?_playlists[id],
  ];

  int catalogRevision = 0;

  void resumeContent() {
    catalogRevision++;
    notifyListeners();
    refreshContent();
  }

  Future<void>? _refreshing;
  Future<void> refreshContent() => _refreshing ??=
      Future.wait([
        backend
            .request('GET', '/catalog/client-config', auth: false)
            .then((data) {
              content = ClientContent.fromJson(data);
              notifyListeners();
            })
            .catchError((Object _) {
              /* Keep available settings offline. */
            }),
        backend
            .request('GET', '/catalog/playlists', auth: false)
            .then((data) {
              final entries = (data['entries'] as List).map(
                (r) => CatalogEntry.fromJson(r as Json),
              );
              _playlists = {for (final e in entries) e.id: e};
              notifyListeners();
            })
            .catchError((Object _) {
              /* A failed directory must not hide the home actions. */
            }),
      ]).then<void>((_) {}).whenComplete(() {
        _refreshing = null;
      });

  Guest? guest;
  AppState(this.prefs);
  String? get activeGame => prefs.getString('active_game');
  Future<void> setActiveGame(String? id) async {
    if (activeGame == id) return;
    if (id == null) {
      await prefs.remove('active_game');
    } else {
      await prefs.setString('active_game', id);
    }
    notifyListeners();
  }

  String get nickname => guest?.nickname ?? prefs.getString('nickname') ?? '玩家';
  int get avatar => guest?.avatar ?? prefs.getInt('avatar') ?? 0;
  double get best => prefs.getDouble('best_v3') ?? 0;
  List<CatalogEntry> entries(String key) => (prefs.getStringList(key) ?? [])
      .map((e) => CatalogEntry.fromJson(jsonDecode(e) as Json))
      .toList();
  bool isFavorite(CatalogEntry e) =>
      entries('favorites').any((v) => v.key == e.key);
  Future<void> favorite(CatalogEntry e) async {
    final list = entries('favorites');
    if (isFavorite(e)) {
      list.removeWhere((x) => x.key == e.key);
    } else {
      list.insert(0, e);
    }
    await prefs.setStringList(
      'favorites',
      list.map((v) => jsonEncode(v.toJson())).toList(),
    );
    notifyListeners();
  }

  Future<void> remember(CatalogEntry e) async {
    final list = entries('recent')..removeWhere((x) => x.key == e.key);
    list.insert(0, e);
    await prefs.setStringList(
      'recent',
      list.take(8).map((v) => jsonEncode(v.toJson())).toList(),
    );
    notifyListeners();
  }

  Future<void> saveBest(double score) async {
    if (score > best) {
      await prefs.setDouble('best_v3', score);
      notifyListeners();
    }
  }

  Future<void> loadProfile() async {
    try {
      guest = await backend.profile();
      await prefs.setString('nickname', guest!.nickname);
      await prefs.setInt('avatar', guest!.avatar);
      notifyListeners();
    } catch (_) {
      /* Home stays usable offline; opening a game reports connection failures. */
    }
  }

  Future<void> saveProfile(String nickname, int avatar) async {
    guest = await backend.updateProfile(nickname, avatar);
    await prefs.setString('nickname', guest!.nickname);
    await prefs.setInt('avatar', avatar);
    notifyListeners();
  }

  @override
  void dispose() {
    backend.close();
    super.dispose();
  }
}
