import 'package:chessx/engine/practice_difficulty.dart';

/// Local chess engine used by practice mode.
abstract class ChessEngine {
  Future<void> start();

  /// Apply a practice difficulty (UCI Elo and/or Skill Level).
  Future<void> setDifficulty(PracticeDifficulty difficulty);

  /// Returns a UCI move like `e7e5` or `e7e8q`.
  Future<String> bestMove({
    required String fen,
    required List<String> uciMoves,
    required PracticeDifficulty difficulty,
  });

  /// Abort any in-flight search and unblock the engine queue.
  /// Safe to call when idle.
  Future<void> cancelSearch() async {}

  Future<void> dispose();
}
