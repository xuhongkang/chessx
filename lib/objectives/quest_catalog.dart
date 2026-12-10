import 'package:chessx/objectives/models.dart';

class QuestOption {
  const QuestOption({
    required this.id,
    required this.label,
    this.squares = const [],
  });
  final String id;
  final String label;

  /// Board squares this choice is about (previewed on hover).
  final List<String> squares;
}

class QuestDefinition {
  const QuestDefinition({required this.id, required this.options});

  final QuestId id;

  /// Empty when options depend on the position (see
  /// `ObjectivesController.optionsFor`).
  final List<QuestOption> options;

  String get title => id.title;
  String get prompt => id.prompt;
}

const questCatalog = <QuestId, QuestDefinition>{
  QuestId.chooseStance: QuestDefinition(
    id: QuestId.chooseStance,
    options: [
      QuestOption(id: 'attack', label: 'Attack'),
      QuestOption(id: 'strategic', label: 'Strategic'),
      QuestOption(id: 'defend', label: 'Defend'),
    ],
  ),
  QuestId.openOrClosed: QuestDefinition(
    id: QuestId.openOrClosed,
    options: [
      QuestOption(id: 'open', label: 'Open'),
      QuestOption(id: 'semi_open', label: 'Semi-open'),
      QuestOption(id: 'closed', label: 'Closed'),
    ],
  ),
  QuestId.pieceToFix: QuestDefinition(id: QuestId.pieceToFix, options: []),
  QuestId.rookPlan: QuestDefinition(
    id: QuestId.rookPlan,
    options: [
      QuestOption(id: 'open_file', label: 'Take a file'),
      QuestOption(id: 'seventh', label: 'Invade the 7th'),
      QuestOption(id: 'double', label: 'Double up'),
      QuestOption(id: 'behind_passer', label: 'Back a passer'),
    ],
  ),
  QuestId.endgamePlan: QuestDefinition(
    id: QuestId.endgamePlan,
    options: [
      QuestOption(id: 'king', label: 'King to the center'),
      QuestOption(id: 'passer', label: 'Run a passed pawn'),
      QuestOption(id: 'target', label: 'Win a weak pawn'),
    ],
  ),
  QuestId.strategicSquares: QuestDefinition(
    id: QuestId.strategicSquares,
    options: [],
  ),
  QuestId.trapAwareness: QuestDefinition(
    id: QuestId.trapAwareness,
    options: [
      QuestOption(id: 'understood', label: 'Got it — avoid the trap'),
      QuestOption(id: 'study', label: 'I want to study it'),
    ],
  ),
  QuestId.kingHome: QuestDefinition(
    id: QuestId.kingHome,
    options: [
      QuestOption(id: 'short', label: 'Castle short'),
      QuestOption(id: 'long', label: 'Castle long'),
      QuestOption(id: 'center', label: 'Stay central for now'),
    ],
  ),
  QuestId.pawnBreak: QuestDefinition(
    id: QuestId.pawnBreak,
    options: [
      QuestOption(id: 'queenside', label: 'Queenside break'),
      QuestOption(id: 'center', label: 'Central break'),
      QuestOption(id: 'kingside', label: 'Kingside break'),
    ],
  ),
};
