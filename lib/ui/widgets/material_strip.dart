import 'package:material_ui/material_ui.dart';

import 'package:flutter_animate/flutter_animate.dart';

import 'package:chessx/game/game_session.dart';
import 'package:chessx/tactics/position_grade.dart';
import 'package:chessx/ui/settings/app_settings.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/theme/app_colors.dart';
import 'package:chessx/ui/theme/app_motion.dart';
import 'package:chessx/ui/theme/app_type.dart';

/// Point advantage as a row of pips — kept separate from objectives.
class MaterialStrip extends StatelessWidget {
  const MaterialStrip({super.key, required this.session});

  final GameSession session;

  static const int _maxPips = 9;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([session, AppSettings.instance]),
      builder: (context, _) {
        final snap = session.objectives.materialSnapshot(
          session.chess,
          session.orientationWhite,
        );
        final delta = snap.deltaForPlayer;
        final color = delta > 0
            ? AppColors.accentGreen
            : (delta < 0 ? AppColors.accentHot : AppColors.textSecondary);
        return PxBox(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Builder(
            builder: (context) {
              return Row(
                children: [
                  Text('MATERIAL', style: AppType.label()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final fit = (c.maxWidth / 10).floor().clamp(
                          0,
                          _maxPips,
                        );
                        final pips = delta.abs().clamp(0, fit);
                        return Row(
                          children: [
                            for (var i = 0; i < fit; i++)
                              Container(
                                width: 8,
                                height: 8,
                                margin: const EdgeInsets.only(right: 2),
                                color: i < pips
                                    ? color
                                    : AppColors.surfaceElevated,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: Px.unit * 2),
                  Text(
                    delta == 0 ? '=' : (delta > 0 ? '+$delta' : '$delta'),
                    style: AppType.display(size: 16, color: color, height: 1),
                  ),
                  const SizedBox(width: Px.unit * 2),
                  if (AppSettings.instance.positionGrade &&
                      session.playerGrade != null)
                    _GradeBadge(
                      grade: session.playerGrade!,
                      trend: session.gradeTrend,
                      points: 'W${snap.whitePoints} B${snap.blackPoints}',
                    )
                  else
                    Text(
                      'W${snap.whitePoints} B${snap.blackPoints}',
                      style: AppType.label(),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

Color gradeLetterColor(PositionGrade g) => switch (g) {
  PositionGrade.aPlus || PositionGrade.a => AppColors.accentGreen,
  PositionGrade.b => PixelPalette.lime,
  PositionGrade.c => PixelPalette.mist,
  PositionGrade.d => AppColors.accent,
  PositionGrade.dMinus => PixelPalette.orange,
  PositionGrade.f => AppColors.danger,
};

/// The position's letter grade for the player; pops when it changes.
class _GradeBadge extends StatelessWidget {
  const _GradeBadge({
    required this.grade,
    required this.trend,
    required this.points,
  });

  final PositionGrade grade;
  final int trend;
  final String points;

  @override
  Widget build(BuildContext context) {
    final color = gradeLetterColor(grade);
    return Tooltip(
      message:
          'Position: ${grade.label} (quick read, not an engine)\n'
          'Material $points',
      child: Row(
        key: const ValueKey('position-grade'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trend != 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: RotatedBox(
                quarterTurns: trend > 0 ? 0 : 2,
                child: CustomPaint(
                  size: const Size(8, 6),
                  painter: _TrianglePainter(color),
                ),
              ),
            ),
          Container(
                constraints: const BoxConstraints(minWidth: 30),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                color: color,
                alignment: Alignment.center,
                child: Text(
                  grade.letter,
                  style: AppType.display(
                    size: 16,
                    color: PixelPalette.ink,
                    height: 1,
                  ),
                ),
              )
              .animate(key: ValueKey(grade))
              .scaleXY(
                begin: 1.35,
                end: 1,
                duration: AppMotion.normal,
                curve: Curves.easeOutBack,
              ),
        ],
      ),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  _TrianglePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    final w = size.width;
    final h = size.height;
    for (var row = 0; row < h; row += 2) {
      final inset = (h - row - 2) / h * w / 2;
      canvas.drawRect(
        Rect.fromLTWH(inset, row.toDouble(), w - inset * 2, 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter old) => old.color != color;
}
