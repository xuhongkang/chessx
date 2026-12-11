import 'dart:math' as math;

/// Winning chances (0–100) for a side whose evaluation is [cp] centipawns.
/// Lichess's published curve: a pawn decides a lot when the game is level
/// and very little once it is already won or lost.
double winPercent(int cp) {
  final c = cp.clamp(-1000, 1000);
  return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * c)) - 1);
}

/// Accuracy (0–100) of a move that took winning chances from [before] to
/// [after], both from the mover's side. [before] assumes the best move, so a
/// perfect move scores 100 and anything else less.
double moveAccuracy(double before, double after) {
  final loss = math.max(0.0, before - after);
  final acc = 103.1668 * math.exp(-0.04354 * loss) - 3.1669;
  return acc.clamp(0.0, 100.0);
}

/// A running accuracy that starts at a middling 75 and floats with play.
///
/// Two parts: recent form (a moving average that recovers within a few good
/// moves) and the whole game (a harmonic mean, which a single big blunder
/// drags down for good). Both start as if a couple of 75s had been played.
class AccuracyTracker {
  static const double start = 75;
  static const double _formWeight = 0.3;
  static const double _priorMoves = 2;

  /// Harmonic-mean floor: one move can sink the game score, not zero it.
  static const double _floor = 5;

  double form = start;
  double _inverseSum = _priorMoves / start;
  double _count = _priorMoves;
  int moves = 0;

  void add(double accuracy) {
    form += _formWeight * (accuracy - form);
    _inverseSum += 1 / math.max(accuracy, _floor);
    _count++;
    moves++;
  }

  /// Whole-game accuracy so far.
  double get game => _count / _inverseSum;

  /// What the letter shows.
  double get score => 0.6 * form + 0.4 * game;
}
