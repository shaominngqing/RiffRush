import 'models.dart';

/// The tap is immutable: retries submit the same choice and time.
typedef AnswerTap = ({String url, int index, int choice, int elapsedMs});

class RoundScore {
  final int? choice;
  final bool correct;
  final int streak;
  final RoundAward award;
  final double total;
  const RoundScore(
    this.choice,
    this.correct,
    this.streak,
    this.award,
    this.total,
  );

  const RoundScore.timeout(double total)
    : this(null, false, 0, (
        elapsed: 10000,
        base: 0,
        combo: 0,
        perfect: 0,
      ), total);

  double get gain => award.base + award.combo + award.perfect;
}
