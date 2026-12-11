import 'dart:async';

import 'package:chess/chess.dart' as ch;

import 'package:chessx/engine/stockfish_analyst.dart';
import 'package:chessx/tactics/accuracy.dart';
import 'package:chessx/tactics/move_insight.dart';

/// The player's running accuracy for the current game.
///
/// Scores the positions just before and after each of the player's moves —
/// with Stockfish where it runs, the quick static read elsewhere — and feeds
/// the winning chances each move gave up into an [AccuracyTracker].
class AccuracyWatch {
  AccuracyWatch({required this.analyst, required this.onChange});

  final PositionAnalyst? analyst;
  final void Function() onChange;

  static const _thinkTime = Duration(milliseconds: 150);

  /// Evaluations in centipawns from White's side, by position key.
  final Map<String, int> _evals = {};
  final Set<String> _pending = {};
  bool _closed = false;

  /// Positions 0..n of the game, and plies with only one legal move.
  List<String> _fens = const [];
  Set<int> _forced = const {};
  bool _playerWhite = true;
  int _bookPlies = 0;

  /// Null until a move of the player's has been scored.
  AccuracyTracker? tracker;

  /// Call whenever the move list or the player's side changes. The first
  /// [bookPlies] moves are known theory and aren't scored.
  void update(
    List<String> uciMoves, {
    required bool playerWhite,
    required int bookPlies,
  }) {
    final replay = ch.Chess();
    final fens = [replay.fen];
    final forced = <int>{};
    for (var i = 0; i < uciMoves.length; i++) {
      final m = uciMoves[i];
      if (replay.moves().length <= 1) forced.add(i);
      if (m.length < 4 ||
          !replay.move({
            'from': m.substring(0, 2),
            'to': m.substring(2, 4),
            if (m.length > 4) 'promotion': m[4],
          })) {
        break;
      }
      fens.add(replay.fen);
    }
    _fens = fens;
    _forced = forced;
    _playerWhite = playerWhite;
    _bookPlies = bookPlies;
    _recompute(request: true);
  }

  void _recompute({bool request = false}) {
    final fens = _fens;
    AccuracyTracker? next;
    for (var i = 0; i + 1 < fens.length; i++) {
      if (i.isEven != _playerWhite || _forced.contains(i) || i < _bookPlies) {
        continue;
      }
      final before = _eval(fens[i], request);
      final after = _eval(fens[i + 1], request);
      if (before == null || after == null) continue;
      final sign = _playerWhite ? 1 : -1;
      next ??= AccuracyTracker();
      next.add(
        moveAccuracy(winPercent(before * sign), winPercent(after * sign)),
      );
    }
    tracker = next;
  }

  int? _eval(String fen, bool request) {
    final key = _key(fen);
    final known = _evals[key];
    if (known != null || !request) return known;
    final a = analyst;
    if (a == null || _terminal(fen)) {
      return _evals[key] = evaluateFen(fen);
    }
    if (_pending.add(key)) unawaited(_analyse(a, fen, key));
    return null;
  }

  Future<void> _analyse(PositionAnalyst a, String fen, String key) async {
    final lines = await a.analyse(fen, lines: 1, time: _thinkTime);
    _pending.remove(key);
    if (_closed) return;
    final white = fen.split(' ')[1] == 'w';
    _evals[key] = lines.isEmpty
        ? evaluateFen(fen)
        : (white ? lines.first.score : -lines.first.score);
    _recompute();
    onChange();
  }

  static bool _terminal(String fen) {
    final g = ch.Chess();
    if (!g.load(fen)) return true;
    return g.game_over;
  }

  /// Board, side, castling and en passant; move counters don't change it.
  static String _key(String fen) => fen.split(' ').take(4).join(' ');

  Future<void> dispose() async {
    _closed = true;
    await analyst?.dispose();
  }
}
