import 'package:material_ui/material_ui.dart';

import 'package:chessx/tactics/move_insight.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/theme/app_colors.dart';

String gradeSprite(MoveGrade g) => 'mark_${g.name}';

Color gradeColor(MoveGrade g) => switch (g) {
  MoveGrade.brilliant => PixelPalette.cyan,
  MoveGrade.great => PixelPalette.sky,
  MoveGrade.interesting => PixelPalette.lime,
  MoveGrade.dubious => PixelPalette.coin,
  MoveGrade.mistake => PixelPalette.orange,
  MoveGrade.blunder => PixelPalette.red,
  MoveGrade.book => PixelPalette.mist,
};

Color tacticColor(TacticKind k) => switch (k) {
  TacticKind.fork => PixelPalette.coin,
  TacticKind.pin => PixelPalette.sky,
  TacticKind.skewer => PixelPalette.orange,
  TacticKind.discovered => PixelPalette.lime,
  TacticKind.doubleCheck => PixelPalette.red,
  TacticKind.checkmate => PixelPalette.red,
};

/// The grade coin as a pixel sprite, with a tooltip naming it.
class GradeCoin extends StatelessWidget {
  const GradeCoin(this.grade, {super.key, this.size = 16, this.note});

  final MoveGrade grade;
  final double size;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: note == null ? grade.label : '${grade.label}: $note',
      child: PxSprite(gradeSprite(grade), size: size),
    );
  }
}
