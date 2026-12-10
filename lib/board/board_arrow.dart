import 'dart:ui' show Color;

/// Square-to-square arrow, drawn like a right-click annotation.
/// [color] null means the player's own annotation color.
class BoardArrow {
  const BoardArrow({required this.from, required this.to, this.color});

  final String from;
  final String to;
  final Color? color;

  @override
  bool operator ==(Object other) =>
      other is BoardArrow &&
      other.from == from &&
      other.to == to &&
      other.color == color;

  @override
  int get hashCode => Object.hash(from, to, color);
}

/// Arrow colors for annotations the app draws (palette values, ~90% alpha).
abstract final class ArrowTone {
  /// An idea worth pursuing: a route, a target, a lever.
  static const plan = Color(0xE6A7F070);

  /// Pressure or danger: attackers, refutations, mistakes.
  static const threat = Color(0xE6EF5F6F);

  /// Where a piece or pawn is heading.
  static const route = Color(0xE673EFF7);
}
