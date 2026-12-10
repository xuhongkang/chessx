import 'package:chessx/coach/coach_cast.dart';
import 'package:chessx/objectives/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const rare = {CoachCue.brilliant, CoachCue.win, CoachCue.loss, CoachCue.draw};

  test('every coach has several lines for every moment', () {
    for (final c in CoachId.values) {
      for (final cue in CoachCue.values) {
        final lines = c.lines(cue);
        expect(
          lines.length,
          greaterThanOrEqualTo(rare.contains(cue) ? 2 : 3),
          reason: '${c.name}.${cue.name}',
        );
        expect(lines.toSet().length, lines.length, reason: '${c.name} dupes');
      }
    }
  });

  test('coaches bring different calls, and every call gets used', () {
    final sets = {for (final c in CoachId.values) c: c.calls.toSet()};
    for (final a in CoachId.values) {
      expect(sets[a]!.length, greaterThanOrEqualTo(4), reason: a.name);
      for (final b in CoachId.values) {
        if (a.index >= b.index) continue;
        expect(
          sets[a]!.containsAll(sets[b]!) && sets[b]!.containsAll(sets[a]!),
          isFalse,
          reason: '${a.name} and ${b.name} bring the same calls',
        );
      }
    }
    for (final q in QuestId.values) {
      final users = CoachId.values.where((c) => c.calls.contains(q)).length;
      expect(users, inInclusiveRange(2, 6), reason: q.name);
    }
  });
}
