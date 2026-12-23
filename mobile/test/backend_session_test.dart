import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:riffrush/data/backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'a rejected stored guest is replaced once and survives reopening',
    () async {
      const key = 'riffrush_player_session';
      FlutterSecureStorage.setMockInitialValues({
        key: jsonEncode({'sub': 'previous', 'access_token': 'old-token'}),
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var issued = 0;
      final client = MockClient((req) async {
        if (req.url.path.endsWith('/auth/guest')) {
          issued++;
          return http.Response(
            '{"sub":"current","access_token":"new-token"}',
            200,
          );
        }
        if (req.headers['authorization'] == 'Bearer old-token') {
          return http.Response('{"message":"expired"}', 401);
        }
        expect(req.headers['authorization'], 'Bearer new-token');
        return http.Response(
          '{"uid":"current","nickname":"Player","avatar":0}',
          200,
        );
      });
      final api = http.runWithClient(() => BackendClient(prefs), () => client);
      addTearDown(api.close);
      final profiles = await Future.wait([api.profile(), api.profile()]);
      expect(profiles.map((p) => p.uid), ['current', 'current']);
      expect(issued, 1);
      final reopened = BackendClient(prefs);
      addTearDown(reopened.close);
      expect(await reopened.token(), 'new-token');
    },
  );
}
