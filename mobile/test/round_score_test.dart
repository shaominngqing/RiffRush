import 'package:flutter_test/flutter_test.dart';
import 'package:riffrush/data/models.dart';
import 'package:riffrush/data/round_score.dart';
import 'package:riffrush/widgets/game_stage.dart';

void main() {
  test('timeout keeps the score and records no choice', () {
    const result = RoundScore.timeout(1800.6);
    expect((result.choice, result.correct, result.streak), (null, false, 0));
    expect(
      (result.total, result.gain, result.award.elapsed),
      (1800.6, 0, 10000),
    );
  });
  test('a restored game can show a round without a local track', () {
    final game = GameSnapshot.fromJson({
      'id': 'restored',
      'phase': 'finished',
      'host': 'guest',
      'entry': const CatalogEntry(id: 'test', title: '专场').toJson(),
      'index': 0,
      'startsAt': 0,
      'deadline': 0,
      'serverNow': 0,
      'persisted': true,
      'saveError': false,
      'audio': [
        {'url': ''},
      ],
      'players': [],
      'rounds': [
        {'title': '第一首', 'outcome': 'hit', 'elapsed': 1234},
      ],
    });
    final recovered = RoundMemory.fromResult(game.rounds.single, null);
    expect(
      (recovered.title, recovered.correct, recovered.elapsed),
      ('第一首', true, 1234),
    );
    expect(recovered.track, isNull);
  });
}
