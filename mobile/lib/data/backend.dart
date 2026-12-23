import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'models.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  final List<String> suggestions;
  const ApiException(this.message, {this.status, this.suggestions = const []});
  @override
  String toString() => message;
}

class BackendClient {
  static const configuredUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: kIsWeb ? '/api' : '',
  );
  static String get baseUrl {
    if (configuredUrl.isEmpty) {
      if (kDebugMode) return 'http://127.0.0.1:8080';
      throw const ApiException('构建手机端时需要设置 API_BASE_URL');
    }
    return configuredUrl.startsWith('/')
        ? Uri.base.resolve(configuredUrl).toString()
        : configuredUrl;
  }
  static const localDev = bool.fromEnvironment('LOCAL_DEV');
  final http.Client _http = http.Client();
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  final SharedPreferences prefs;
  String? _token;
  String uid = '';
  Future<String>? _authentication;
  int clockOffset = 0;
  BackendClient(this.prefs);
  void logFailure(String path, Object error, int elapsedMs) {
    debugPrint(
      '[RiffRush network] ${jsonEncode({'time': DateTime.now().toUtc().toIso8601String(), 'path': Uri.parse(path).path, 'elapsedMs': elapsedMs, 'errorType': error.runtimeType.toString(), 'error': error.toString().replaceAll(RegExp(r'https?://\S+'), '<url>')})}',
    );
  }

  int get now => DateTime.now().millisecondsSinceEpoch + clockOffset;
  Future<String> token({String? rejected}) {
    if (_token != null && _token != rejected) {
      return Future.value(_token);
    }
    _token = null;
    return _authentication ??= _authenticate(
      renew: rejected != null,
    ).whenComplete(() => _authentication = null);
  }

  Future<String> _authenticate({required bool renew}) async {
    final key = localDev ? 'local_guest:$baseUrl' : 'riffrush_player_session';
    final saved = renew ? null : await _secure.read(key: key);
    late final Json session;
    if (saved != null) {
      session = jsonDecode(saved) as Json;
    } else {
      final deviceId = localDev
          ? await _secure.read(key: 'device_id') ??
                List.generate(
                  24,
                  (_) => Random.secure()
                      .nextInt(256)
                      .toRadixString(16)
                      .padLeft(2, '0'),
                ).join()
          : null;
      if (deviceId != null) {
        await _secure.write(key: 'device_id', value: deviceId);
      }
      final authPath = '/${localDev ? 'dev/guest' : 'auth/guest'}';
      final elapsed = Stopwatch()..start();
      final response = await _http
          .post(
            Uri.parse('$baseUrl$authPath'),
            headers: deviceId == null
                ? null
                : {'Content-Type': 'application/json'},
            body: deviceId == null ? null : jsonEncode({'deviceId': deviceId}),
          )
          .timeout(const Duration(seconds: 25))
          .catchError((Object error, StackTrace stack) {
            logFailure(authPath, error, elapsed.elapsedMilliseconds);
            Error.throwWithStackTrace(error, stack);
          });
      if (response.statusCode != 200) throw const ApiException('游客身份连接失败，请重试');
      session = jsonDecode(response.body) as Json;
      await _secure.write(key: key, value: jsonEncode(session));
    }
    uid = session['sub'] as String;
    _token = session['access_token'] as String;
    return _token!;
  }

  Future<Json> request(
    String method,
    String path, {
    Json? body,
    bool auth = true,
  }) async {
    var sentAt = DateTime.now().millisecondsSinceEpoch;
    try {
      String? access = auth ? await token() : null;
      Future<http.Response> send() {
        final req = http.Request(method, Uri.parse('$baseUrl$path'));
        if (body != null) req.headers['Content-Type'] = 'application/json';
        if (access != null) req.headers['Authorization'] = 'Bearer $access';
        if (body != null) req.body = jsonEncode(body);
        sentAt = DateTime.now().millisecondsSinceEpoch;
        return _http
            .send(req)
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 25));
      }

      var response = await send();
      if (response.statusCode == 401 && access != null) {
        access = await token(rejected: access);
        response = await send();
      }
      if (response.statusCode >= 500) {
        throw ApiException('游戏服务暂时无法连接，请稍后重试', status: response.statusCode);
      }
      final data = jsonDecode(response.body) as Json;
      if (response.statusCode >= 400) {
        throw ApiException(
          data['message'] as String? ?? '连接失败，请稍后重试',
          status: response.statusCode,
          suggestions:
              (data['suggestions'] as List?)?.cast<String>() ?? const [],
        );
      }
      if (data['serverNow'] != null) {
        clockOffset =
            (data['serverNow'] as int) -
            ((sentAt + DateTime.now().millisecondsSinceEpoch) ~/ 2);
      }
      return data;
    } catch (error) {
      logFailure(path, error, DateTime.now().millisecondsSinceEpoch - sentAt);
      if (error is TimeoutException) {
        throw const ApiException('连接有点慢，请检查网络后重试');
      }
      if (error is http.ClientException) {
        throw const ApiException('网络连接中断，请检查网络后重试');
      }
      if (error is FormatException) {
        throw const ApiException('游戏服务返回异常，请稍后重试');
      }
      rethrow;
    }
  }

  Future<Guest> profile() async =>
      Guest.fromJson(await request('GET', '/profile'));
  Future<Guest> updateProfile(String nickname, int avatar) async =>
      Guest.fromJson(
        await request(
          'PUT',
          '/profile',
          body: {'nickname': nickname, 'avatar': avatar},
        ),
      );
  Future<GameSnapshot> create(
    CatalogEntry entry,
    bool room, {
    GameMode mode = GameMode.classic,
    int clipSeconds = 3,
  }) async => GameSnapshot.fromJson(
    await request(
      'POST',
      '/games',
      body: {
        'selection': entry.toJson(),
        'room': room,
        if (room) 'sharedClips': true,
        'autoSwap': true,
        'instantFeedback': true,
        'classicVersion': 3,
        'mode': mode.name,
        'clipSeconds': clipSeconds,
      },
    ),
  );
  Future<GameSnapshot> join(String code) async => GameSnapshot.fromJson(
    await request(
      'POST',
      '/rooms/join',
      body: {
        'code': code,
        'supportsSnippet': true,
        'classicVersion': 3,
        'supportsSharedClips': true,
        'autoSwap': true,
      },
    ),
  );
  Future<int> shareClipStart(
    String id,
    int index,
    int proposedMs, {
    String? url,
  }) async {
    final result = await request(
      'PUT',
      '/games/$id/clips/$index',
      body: {'startMs': proposedMs, 'url': ?url},
    );
    return result['startMs'] as int;
  }

  Future<GameSnapshot> game(String id) async =>
      GameSnapshot.fromJson(await request('GET', '/games/$id'));
  Future<GameSnapshot> action(
    String id,
    String action, [
    Json body = const {},
  ]) async => GameSnapshot.fromJson(
    await request('POST', '/games/$id/$action', body: body),
  );
  Future<String?> artistPortrait(CatalogEntry entry) async {
    final data = await request(
      'GET',
      '/catalog/artist-image?${Uri(queryParameters: {'id': entry.id, 'storefront': entry.storefront}).query}',
      auth: false,
    );
    return data['artwork'] as String?;
  }

  Future<Leaderboard> board(
    String period,
    String scope, {
    int classicVersion = 3,
    GameMode mode = GameMode.classic,
    int clipSeconds = 3,
    int offset = 0,
    int limit = 50,
  }) async => Leaderboard.fromJson(
    await request(
      'GET',
      '/leaderboard?${Uri(queryParameters: {'classicVersion': '$classicVersion', 'period': period, 'scope': scope, 'offset': '$offset', 'limit': '$limit', 'mode': mode.name, 'clipSeconds': '$clipSeconds'}).query}',
    ),
  );
  Future<WebSocketChannel> live(String gameId) async {
    final accessToken = await token();
    final uri = Uri.parse('$baseUrl/live');
    final channel = WebSocketChannel.connect(
      uri.replace(scheme: uri.scheme == 'https' ? 'wss' : 'ws'),
    );
    await channel.ready;
    channel.sink.add(jsonEncode({'token': accessToken, 'gameId': gameId}));
    return channel;
  }

  void close() => _http.close();
}
