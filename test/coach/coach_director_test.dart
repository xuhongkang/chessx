import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/coach/coach_director.dart';
import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/tactics/position_grade.dart';
import 'package:chessx/ui/feedback/feedback_system.dart';

void main() {
  setUp(() => FeedbackSystem.instance.debugSink = (_) {});
  tearDown(() => FeedbackSystem.instance.debugSink = null);

  test('every coach has lines for every cue', () {
    for (final c in CoachId.values) {
      for (final cue in CoachCue.values) {
        expect(c.lines(cue), isNotEmpty, reason: '${c.name} / ${cue.name}');
      }
      expect(c.challenges, hasLength(2));
    }
  });

  test('a busy game never gets more than a dozen lines, none repeated', () {
    final d = CoachDirector(random: math.Random(1))..begin(CoachId.volkov);
    expect(d.current?.cue, CoachCue.start);

    final insights = <int, MoveInsight>{};
    const loud = [
      MoveGrade.brilliant,
      MoveGrade.blunder,
      MoveGrade.great,
      MoveGrade.mistake,
    ];
    for (var ply = 0; ply < 120; ply++) {
      insights[ply] = MoveInsight(
        uci: 'e2e4',
        byWhite: ply.isEven,
        grade: loud[ply % loud.length],
        tactics: const [
          TacticHit(TacticKind.fork, 'e4', ['d6', 'f6']),
        ],
      );
      d.observe(
        CoachSnapshot(
          plies: ply + 1,
          playerWhite: true,
          insights: insights,
          grade: ply.isEven ? PositionGrade.aPlus : PositionGrade.f,
          objectivesJustDone: 1,
          playerGaveCheck: ply.isEven,
        ),
      );
    }
    expect(d.history.length, lessThanOrEqualTo(CoachDirector.budget - 1));
    final texts = d.history.map((l) => l.text).toList();
    expect(texts.toSet().length, texts.length);
    for (var i = 1; i < d.history.length; i++) {
      expect(d.history[i].ply - d.history[i - 1].ply, greaterThanOrEqualTo(2));
    }

    d.observe(
      CoachSnapshot(
        plies: 121,
        playerWhite: true,
        insights: insights,
        result: '1-0',
      ),
    );
    expect(d.current?.cue, CoachCue.win);
    expect(d.history.length, lessThanOrEqualTo(CoachDirector.budget));
  });

  test('challenges are judged from the game', () {
    final d = CoachDirector(random: math.Random(2))..begin(CoachId.lee);
    final insights = <int, MoveInsight>{};
    for (var ply = 0; ply < 12; ply++) {
      insights[ply] = MoveInsight(uci: 'a2a3', byWhite: ply.isEven);
      d.observe(
        CoachSnapshot(
          plies: ply + 1,
          playerWhite: true,
          insights: insights,
          castled: ply >= 8,
        ),
      );
    }
    expect(d.challenges[CoachChallenge.castleEarly], ChallengeStatus.done);
    expect(d.challenges[CoachChallenge.keepQueen], ChallengeStatus.open);
  });

  test('no coach, no lines', () {
    final d = CoachDirector()..begin(null);
    d.observe(const CoachSnapshot(plies: 1, playerWhite: true, insights: {}));
    expect(d.history, isEmpty);
    expect(d.active, isFalse);
  });
}
