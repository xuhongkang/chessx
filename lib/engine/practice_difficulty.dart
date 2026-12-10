/// Practice strength tiers.
///
/// At ≥1320 Elo we use Stockfish `UCI_LimitStrength` + `UCI_Elo` (calibrated at
/// longer time controls — short searches play weaker, so move times below are
/// generous enough for the limiter to behave near the labeled Elo).
/// Below Stockfish's Elo floor (1320) we use Skill Level + node caps.
enum PracticeDifficulty {
  rating250(
    elo: 250,
    label: '250',
    subtitle: 'Novice',
    skillLevel: 0,
    maxNodes: 200,
  ),
  rating500(
    elo: 500,
    label: '500',
    subtitle: 'Learner',
    skillLevel: 2,
    maxNodes: 500,
  ),
  rating750(
    elo: 750,
    label: '750',
    subtitle: 'Casual',
    skillLevel: 4,
    maxNodes: 1200,
  ),
  beginner(elo: 1320, label: '1320', subtitle: 'Beginner'),
  intermediate(elo: 1500, label: '1500', subtitle: 'Intermediate'),
  club(elo: 1700, label: '1700', subtitle: 'Club'),
  advanced(elo: 1900, label: '1900', subtitle: 'Advanced'),
  expert(elo: 2100, label: '2100', subtitle: 'Expert'),
  master(elo: 2500, label: '2500', subtitle: 'Master');

  const PracticeDifficulty({
    required this.elo,
    required this.label,
    required this.subtitle,
    this.skillLevel,
    this.maxNodes,
  });

  final int elo;
  final String label;
  final String subtitle;

  /// Used only when [elo] is below Stockfish's UCI_Elo minimum (1320).
  final int? skillLevel;
  final int? maxNodes;

  bool get usesUciElo => elo >= 1320;

  /// Search budget so UCI_Elo can approach the labeled rating.
  Duration get moveTime {
    return switch (this) {
      PracticeDifficulty.rating250 => const Duration(milliseconds: 400),
      PracticeDifficulty.rating500 => const Duration(milliseconds: 500),
      PracticeDifficulty.rating750 => const Duration(milliseconds: 700),
      PracticeDifficulty.beginner => const Duration(milliseconds: 900),
      PracticeDifficulty.intermediate => const Duration(milliseconds: 1200),
      PracticeDifficulty.club => const Duration(milliseconds: 1600),
      PracticeDifficulty.advanced => const Duration(milliseconds: 2200),
      PracticeDifficulty.expert => const Duration(milliseconds: 2800),
      PracticeDifficulty.master => const Duration(milliseconds: 3500),
    };
  }
}
