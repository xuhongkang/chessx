import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/automation/adapters/platform_adapter.dart';
import 'package:chessx/ui/feedback/feedback_intent.dart';
import 'package:chessx/ui/feedback/game_feedback_watcher.dart';

import '../support/fake_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SessionHarness h;
  late List<FeedbackIntent> heard;
  late GameFeedbackWatcher watcher;

  setUp(() async {
    heard = [];
    final harness = SessionHarness.start();
    h = await harness;
    watcher = GameFeedbackWatcher(h.session, emit: heard.add);
  });

  tearDown(() async {
    watcher.dispose();
    await h.dispose();
  });

  test('quiet move, capture, check', () async {
    await h.play(['e4']);
    expect(heard, [FeedbackIntent.move]);

    await h.play(['d5']);
    await h.play(['exd5']);
    expect(heard.last, FeedbackIntent.capture);

    heard.clear();
    await h.play(['e5', 'Bb5+']);
    // Two plies at once: last move classified, plus the check.
    expect(heard, [FeedbackIntent.move, FeedbackIntent.check]);
  });

  test('castling and en passant', () async {
    await h.play(['e4', 'a6', 'e5', 'a5', 'Nf3', 'a4', 'Bc4', 'h6']);
    heard.clear();
    await h.play(['O-O']);
    expect(heard, [FeedbackIntent.castle]);

    await h.play(['d5']);
    await h.play(['exd6']);
    expect(heard.last, FeedbackIntent.capture);
  });

  test('mate plays the result sound, not check', () async {
    await h.play(['f3', 'e5', 'g4']);
    heard.clear();
    await h.play(['Qh4#']);
    expect(heard, [FeedbackIntent.move]);

    await h.emit(const GameOverEvent(result: 'Black wins'));
    expect(heard.last, FeedbackIntent.gameLose);
  });

  test('low time fires once', () async {
    await h.emit(const ClocksEvent(white: '0:09', black: '1:00'));
    await h.emit(const ClocksEvent(white: '0:08', black: '1:00'));
    expect(heard.where((i) => i == FeedbackIntent.lowTime), hasLength(1));
  });

  test('classifyResult from the player perspective', () {
    expect(classifyResult('1-0', playerWhite: true), FeedbackIntent.gameWin);
    expect(classifyResult('1-0', playerWhite: false), FeedbackIntent.gameLose);
    expect(
      classifyResult('Draw by repetition', playerWhite: true),
      FeedbackIntent.gameDraw,
    );
    expect(
      classifyResult('You resigned', playerWhite: true),
      FeedbackIntent.gameLose,
    );
  });
}
