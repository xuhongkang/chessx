import 'dart:async';

import 'package:chess/chess.dart' as ch;

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/automation/selectors/selector_pack.dart';
import 'package:chessx/engine/chess_engine.dart';
import 'package:chessx/engine/engine_factory.dart';
import 'package:chessx/engine/practice_difficulty.dart';

/// Offline practice opponent powered by a local Stockfish (UCI Elo tiers).
class MockDomAdapter implements ChessPlatformAdapter {
  MockDomAdapter({
    ChessEngine? engine,
    this.replyDelay = const Duration(milliseconds: 200),
  }) : _engine = engine ?? createPracticeEngine(),
       pack = SelectorPack(
         version: 1,
         platform: 'practice',
         baseUrl: 'practice://local',
         loginUrl: 'practice://local',
         lobbyUrl: 'practice://local',
         selectors: const {},
         timeControls: const [
           TimeControlOption(
             id: 'unlimited',
             label: 'Unlimited',
             minutes: 0,
             increment: 0,
             category: 'unlimited',
           ),
           TimeControlOption(
             id: '1+0',
             label: '1+0',
             minutes: 1,
             increment: 0,
             category: 'bullet',
           ),
           TimeControlOption(
             id: '3+2',
             label: '3+2',
             minutes: 3,
             increment: 2,
             category: 'blitz',
           ),
           TimeControlOption(
             id: '5+0',
             label: '5+0',
             minutes: 5,
             increment: 0,
             category: 'blitz',
           ),
           TimeControlOption(
             id: '10+0',
             label: '10+0',
             minutes: 10,
             increment: 0,
             category: 'rapid',
           ),
         ],
       );

  /// Artificial pause before showing the engine reply (0 in tests).
  final Duration replyDelay;

  final ChessEngine _engine;
  PracticeDifficulty difficulty = PracticeDifficulty.club;

  @override
  ChessPlatform get platform => ChessPlatform.practice;

  @override
  final SelectorPack pack;

  // sync: true so MatchFound/clocks aren't delayed a microtask past await seek().
  final _controller = StreamController<MatchEvent>.broadcast(sync: true);
  final _chess = ch.Chess();

  TimeControlOption? _tc;
  int _whiteMs = 0;
  int _blackMs = 0;
  bool _unlimited = false;
  bool _playing = false;
  bool _engineThinking = false;
  int? _thinkingGen;
  Timer? _clockTimer;
  Timer? _thinkWatchdog;
  DateTime? _lastTick;
  int _replyGen = 0;
  bool _engineStarted = false;

  bool get engineThinking => _engineThinking;

  /// Wall-clock ceiling for one opponent reply (engine may use less).
  Duration get _replyBudget {
    final ms = difficulty.moveTime.inMilliseconds + 2000;
    return Duration(milliseconds: ms.clamp(800, 5000));
  }

  @override
  Stream<MatchEvent> events() => _controller.stream;

  void _emit(MatchEvent event) {
    if (!_controller.isClosed) _controller.add(event);
  }

  void setDifficulty(PracticeDifficulty value, {int? elo}) {
    difficulty = value;
    this.elo = elo;
  }

  /// Exact engine rating for the picked opponent (see [PracticeOpponent]).
  int? elo;

  Future<void> _ensureEngine() async {
    if (_engineStarted) return;
    await _engine.start();
    await _engine.setDifficulty(difficulty, elo: elo);
    _engineStarted = true;
  }

  @override
  Future<void> attach() async {
    try {
      await _ensureEngine();
    } catch (e) {
      _emit(AdapterErrorEvent(code: 'engine_missing', message: '$e'));
    }
  }

  @override
  Future<AuthResult> signIn({
    required String user,
    required String pass,
  }) async {
    return AuthResult(success: true, username: user.isEmpty ? 'You' : user);
  }

  @override
  Future<PlayerProfile> readProfile() async {
    return const PlayerProfile(username: 'You');
  }

  @override
  List<TimeControlOption> timeControls() => pack.timeControls;

  @override
  Future<void> seek(TimeControlOption tc) async {
    try {
      await _ensureEngine();
      await _engine.setDifficulty(difficulty, elo: elo);
    } catch (e) {
      _emit(AdapterErrorEvent(code: 'engine_missing', message: '$e'));
      return;
    }

    _tc = tc;
    _unlimited = tc.category == 'unlimited' || tc.minutes <= 0;
    _stopClock();
    _clearThinking();
    _replyGen++;
    _playing = false;
    _emit(const SearchingEvent());

    _chess.reset();
    if (_unlimited) {
      _whiteMs = 0;
      _blackMs = 0;
    } else {
      _whiteMs = tc.minutes * 60 * 1000;
      _blackMs = tc.minutes * 60 * 1000;
    }
    _playing = true;
    _emit(const MatchFoundEvent(url: 'practice://local'));
    _emitClocks();
    if (!_unlimited) _startClock();
  }

  @override
  Future<void> cancelSeek() async {
    _playing = false;
    _clearThinking();
    _stopClock();
    _emit(const SeekCancelledEvent());
  }

  Future<void> _supersedeInflightReply() async {
    _replyGen++;
    _clearThinking();
    try {
      await _engine.cancelSearch().timeout(const Duration(milliseconds: 600));
    } catch (_) {}
  }

  void _setThinking(int gen) {
    _thinkWatchdog?.cancel();
    _thinkingGen = gen;
    _engineThinking = true;
    _emit(const OpponentThinkingEvent(thinking: true));
    // Absolute UI safety net — never leave the spinner on.
    _thinkWatchdog = Timer(_replyBudget + const Duration(seconds: 2), () {
      if (_thinkingGen == gen) {
        _clearThinking();
        if (_playing &&
            !_chess.game_over &&
            _chess.turn == ch.Color.BLACK &&
            gen == _replyGen) {
          _playRandomFallback();
        }
      }
    });
  }

  void _clearThinking({int? onlyGen}) {
    if (onlyGen != null && _thinkingGen != onlyGen) return;
    _thinkWatchdog?.cancel();
    _thinkWatchdog = null;
    _thinkingGen = null;
    if (_engineThinking) {
      _engineThinking = false;
      _emit(const OpponentThinkingEvent(thinking: false));
    }
  }

  @override
  Future<void> playMove(String uci) async {
    if (!_playing) return;

    // Never block the player's move on a stuck search — cancel and proceed.
    if (_engineThinking) {
      await _supersedeInflightReply();
    }

    if (uci.length < 4) {
      throw StateError('Invalid UCI: $uci');
    }

    final from = uci.substring(0, 2);
    final to = uci.substring(2, 4);
    final promo = uci.length > 4 ? uci[4] : null;
    final move = <String, String>{'from': from, 'to': to, 'promotion': ?promo};

    final ok = _chess.move(move);
    if (!ok) {
      throw StateError('Illegal move: $uci');
    }

    _creditIncrement(movedWhite: _chess.turn == ch.Color.BLACK);
    _emitMoves();
    _emitClocks();

    if (_chess.game_over) {
      _finishGame();
      return;
    }

    final gen = ++_replyGen;
    // ignore: unawaited_futures
    _replyAsOpponent(gen);
  }

  Future<void> _replyAsOpponent(int gen) async {
    if (replyDelay > Duration.zero) {
      await Future<void>.delayed(replyDelay);
    }
    if (gen != _replyGen || !_playing || _controller.isClosed) return;
    if (_chess.turn != ch.Color.BLACK) return;

    _setThinking(gen);

    try {
      final fen = _chess.fen;
      final history = _chess.getHistory({'verbose': true});
      final uciMoves = <String>[];
      for (final m in history) {
        if (m is Map) {
          final from = m['from']?.toString();
          final to = m['to']?.toString();
          final promo = m['promotion']?.toString() ?? '';
          if (from != null && to != null) uciMoves.add('$from$to$promo');
        }
      }

      final best = await _engine
          .bestMove(fen: fen, uciMoves: uciMoves, difficulty: difficulty)
          .timeout(
            _replyBudget,
            onTimeout: () => throw TimeoutException('engine watchdog'),
          );
      if (gen != _replyGen || !_playing) return;

      final applied = _applyUci(best);
      if (!applied) {
        _emit(
          const AdapterErrorEvent(
            code: 'engine_illegal',
            message: 'Engine move illegal — picking a legal fallback',
          ),
        );
        _playRandomFallback();
        return;
      }

      _creditIncrement(movedWhite: false);
      _emitMoves();
      _emitClocks();

      if (_chess.game_over) {
        _finishGame();
      }
    } catch (e) {
      if (gen == _replyGen) {
        // Cancel the wedged search so the next move isn't queued behind it.
        try {
          await _engine.cancelSearch().timeout(
            const Duration(milliseconds: 800),
          );
        } catch (_) {}
        _emit(
          AdapterErrorEvent(code: 'engine_move', message: 'Engine error: $e'),
        );
        _playRandomFallback();
      }
    } finally {
      if (_playing &&
          gen == _replyGen &&
          !_chess.game_over &&
          _chess.turn == ch.Color.BLACK) {
        _playRandomFallback();
      }
      _clearThinking(onlyGen: gen);
      _emitClocks();
    }
  }

  bool _applyUci(String uci) {
    if (uci.length < 4) return false;
    final from = uci.substring(0, 2);
    final to = uci.substring(2, 4);
    final promo = uci.length > 4 ? uci[4] : null;
    return _chess.move(<String, String>{
      'from': from,
      'to': to,
      'promotion': ?promo,
    });
  }

  void _playRandomFallback() {
    if (!_playing || _chess.turn != ch.Color.BLACK) return;
    final legal = _chess.moves({'verbose': true});
    if (legal.isEmpty) {
      _finishGame();
      return;
    }
    final pick = legal.first;
    if (pick is! Map) {
      _finishGame();
      return;
    }
    if (!_chess.move(pick)) return;
    _creditIncrement(movedWhite: false);
    _emitMoves();
    _emitClocks();
    if (_chess.game_over) _finishGame();
  }

  void _creditIncrement({required bool movedWhite}) {
    if (_unlimited) return;
    final inc = (_tc?.increment ?? 0) * 1000;
    if (inc <= 0) return;
    if (movedWhite) {
      _whiteMs += inc;
    } else {
      _blackMs += inc;
    }
  }

  void _emitMoves() {
    final verbose = _chess.getHistory({'verbose': true});
    final sans = <String>[];
    final ucis = <String>[];
    for (final m in verbose) {
      if (m is Map) {
        final san = m['san']?.toString();
        final from = m['from']?.toString();
        final to = m['to']?.toString();
        final promo = m['promotion']?.toString() ?? '';
        if (san != null) sans.add(san);
        if (from != null && to != null) ucis.add('$from$to$promo');
      }
    }
    // Fallback if verbose shape differs.
    if (sans.isEmpty) {
      final history = _chess.getHistory();
      sans.addAll(history.map((e) => e.toString()));
    }
    _emit(
      MovesEvent(
        moves: sans,
        uciMoves: ucis,
        fen: _chess.fen,
        url: 'practice://local',
      ),
    );
  }

  void _emitClocks() {
    if (_unlimited) {
      _emit(const ClocksEvent(white: '∞', black: '∞'));
      return;
    }
    _emit(ClocksEvent(white: _formatMs(_whiteMs), black: _formatMs(_blackMs)));
  }

  String _formatMs(int ms) {
    final totalSec = (ms / 1000).floor().clamp(0, 99 * 60);
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _startClock() {
    _stopClock();
    if (_unlimited) return;
    _lastTick = DateTime.now();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!_playing || _unlimited) return;
      // Pause while the engine thinks so the player isn't punished for AI latency.
      if (_engineThinking) {
        _lastTick = DateTime.now();
        return;
      }
      final now = DateTime.now();
      final last = _lastTick ?? now;
      final delta = now.difference(last).inMilliseconds;
      _lastTick = now;
      if (delta <= 0) return;

      if (_chess.turn == ch.Color.WHITE) {
        _whiteMs = (_whiteMs - delta).clamp(0, 24 * 60 * 60 * 1000);
        if (_whiteMs <= 0) {
          _playing = false;
          _stopClock();
          _emitClocks();
          _emit(const GameOverEvent(result: 'Black wins on time'));
          return;
        }
      } else {
        _blackMs = (_blackMs - delta).clamp(0, 24 * 60 * 60 * 1000);
        if (_blackMs <= 0) {
          _playing = false;
          _stopClock();
          _emitClocks();
          _emit(const GameOverEvent(result: 'White wins on time'));
          return;
        }
      }
      _emitClocks();
    });
  }

  void _stopClock() {
    _clockTimer?.cancel();
    _clockTimer = null;
    _lastTick = null;
  }

  void _finishGame() {
    _playing = false;
    _clearThinking();
    _stopClock();
    final result = _chess.in_checkmate
        ? (_chess.turn == ch.Color.WHITE
              ? 'Black wins by checkmate'
              : 'White wins by checkmate')
        : _chess.in_stalemate
        ? 'Draw by stalemate'
        : 'Draw';
    _emit(GameOverEvent(result: result));
  }

  @override
  Future<void> resign() async {
    if (!_playing) return;
    _playing = false;
    _replyGen++;
    _clearThinking();
    _stopClock();
    try {
      await _engine.cancelSearch();
    } catch (_) {}
    _emit(const GameOverEvent(result: 'You resigned'));
  }

  @override
  @override
  Future<void> offerDraw() async {
    if (!_playing) return;
    _playing = false;
    _replyGen++;
    _clearThinking();
    _stopClock();
    try {
      await _engine.cancelSearch();
    } catch (_) {}
    _emit(const GameOverEvent(result: 'Draw by agreement'));
  }

  @override
  Future<void> dispose() async {
    _playing = false;
    _replyGen++;
    _clearThinking();
    _stopClock();
    await _engine.dispose();
    await _controller.close();
  }
}
