import 'package:chessx/board/piece_tracker.dart';
import 'package:chessx/game/game_session.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';
import 'package:chessx/ui/widgets/chess_clock.dart';

/// Turns [GameSession] state changes into game sounds (move, capture,
/// check, results, low time). Read-only: it never touches the session.
class GameFeedbackWatcher {
  GameFeedbackWatcher(this.session, {void Function(FeedbackIntent)? emit})
    : _emit = emit ?? FeedbackSystem.instance.emit {
    _phase = session.phase;
    _moves = session.uciMoves.length;
    _placement = boardPlacement(session.chess);
    _result = session.gameResult;
    session.addListener(_onChange);
  }

  static const int lowTimeSeconds = 10;

  final GameSession session;
  final void Function(FeedbackIntent) _emit;

  late SessionPhase _phase;
  late int _moves;
  late Map<String, String> _placement;
  String? _result;
  bool _lowTimeFired = false;

  void dispose() => session.removeListener(_onChange);

  void _onChange() {
    final phase = session.phase;
    if (phase == SessionPhase.playing &&
        _phase != SessionPhase.playing &&
        session.uciMoves.isEmpty) {
      _emit(FeedbackIntent.gameStart);
      _lowTimeFired = false;
    }
    _phase = phase;

    final moves = session.uciMoves.length;
    if (moves != _moves) {
      if (moves > _moves) _onMoves(moves - _moves);
      _moves = moves;
      _placement = boardPlacement(session.chess);
    }

    final result = session.gameResult;
    if (result != null && _result == null) {
      _emit(classifyResult(result, playerWhite: session.orientationWhite));
    }
    _result = result;

    _checkLowTime();
  }

  void _onMoves(int added) {
    final uci = session.uciMoves.last;
    if (added > 2 || uci.length < 4) {
      _emit(FeedbackIntent.move);
      return;
    }
    final from = uci.substring(0, 2);
    final to = uci.substring(2, 4);
    final mover = _placement[from];
    final isPawn = mover?.endsWith('P') ?? false;
    final isKing = mover?.endsWith('K') ?? false;
    final capture = _placement.containsKey(to) || (isPawn && from[0] != to[0]);
    final castle = isKing && (from.codeUnitAt(0) - to.codeUnitAt(0)).abs() == 2;

    _emit(
      uci.length > 4
          ? FeedbackIntent.promote
          : castle
          ? FeedbackIntent.castle
          : capture
          ? FeedbackIntent.capture
          : FeedbackIntent.move,
    );
    if (session.chess.in_check && !session.chess.in_checkmate) {
      _emit(FeedbackIntent.check);
    }
  }

  void _checkLowTime() {
    if (_lowTimeFired || session.phase != SessionPhase.playing) return;
    final raw = session.orientationWhite
        ? session.whiteClock
        : session.blackClock;
    final secs = clockSeconds(raw);
    if (secs != null && secs < lowTimeSeconds) {
      _lowTimeFired = true;
      _emit(FeedbackIntent.lowTime);
    }
  }
}

/// Maps a site/engine result string to win / lose / draw for the player.
FeedbackIntent classifyResult(String result, {required bool playerWhite}) {
  final r = result.toLowerCase();
  bool has(String s) => r.contains(s);

  if (has('draw') || has('½') || has('stalemate') || has('1/2')) {
    return FeedbackIntent.gameDraw;
  }
  if (has('you resigned') || has('you lost') || has('you lose')) {
    return FeedbackIntent.gameLose;
  }
  if (has('you won') || has('you win')) return FeedbackIntent.gameWin;

  final whiteWon =
      has('white wins') ||
      has('white won') ||
      has('white is victorious') ||
      has('black resigned') ||
      has('1-0');
  final blackWon =
      has('black wins') ||
      has('black won') ||
      has('black is victorious') ||
      has('white resigned') ||
      has('0-1');
  if (whiteWon != blackWon) {
    return whiteWon == playerWhite
        ? FeedbackIntent.gameWin
        : FeedbackIntent.gameLose;
  }
  return FeedbackIntent.notify;
}
