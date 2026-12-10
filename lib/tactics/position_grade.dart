/// Letter grade for a position from one side's point of view.
enum PositionGrade {
  aPlus('A+', 'Winning'),
  a('A', 'Clearly better'),
  b('B', 'Slightly better'),
  c('C', 'Balanced'),
  d('D', 'Slightly worse'),
  dMinus('D-', 'Clearly worse'),
  f('F', 'Losing');

  const PositionGrade(this.letter, this.label);
  final String letter;
  final String label;

  /// [cp] is the evaluation from the graded side (positive = good for them).
  static PositionGrade fromCentipawns(int cp) {
    if (cp >= 500) return aPlus;
    if (cp >= 250) return a;
    if (cp >= 90) return b;
    if (cp > -90) return c;
    if (cp > -250) return d;
    if (cp > -500) return dMinus;
    return f;
  }
}
