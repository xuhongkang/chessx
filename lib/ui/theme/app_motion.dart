import 'package:material_ui/material_ui.dart';

/// Quantizes [base] into [steps] discrete frames so motion snaps like
/// sprite animation instead of gliding.
class StepCurve extends Curve {
  const StepCurve(this.steps, [this.base = Curves.linear]);

  final int steps;
  final Curve base;

  @override
  double transformInternal(double t) =>
      (base.transform(t) * steps).floor() / steps;
}

abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 80);
  static const Duration normal = Duration(milliseconds: 140);
  static const Duration slow = Duration(milliseconds: 220);
  static const Duration pieceSlide = Duration(milliseconds: 120);
  static const Duration blink = Duration(milliseconds: 530);
  static const Duration seekPulse = Duration(milliseconds: 900);

  static const Curve snappy = StepCurve(4, Curves.easeOutCubic);
  static const Curve slide = StepCurve(6, Curves.easeOutQuad);

  /// Quick overshoot for things that pop into existence.
  static const Curve pop = StepCurve(5, Cubic(0.34, 1.56, 0.64, 1));
}
