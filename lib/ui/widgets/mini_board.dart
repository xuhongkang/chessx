import 'package:chess/chess.dart' as ch;
import 'package:material_ui/material_ui.dart';

import 'package:chessx/board/board_arrow.dart';
import 'package:chessx/board/board_painters.dart';
import 'package:chessx/ui/arcade/px_sprite.dart';
import 'package:chessx/ui/arcade/px_tokens.dart';
import 'package:chessx/ui/theme/app_colors.dart';

/// Read-only board for browsing positions (database, previews).
class MiniBoard extends StatelessWidget {
  const MiniBoard({
    super.key,
    required this.fen,
    this.highlights = const {},
    this.arrows = const [],
    this.lastMove,
    this.flipped = false,
  });

  final String fen;
  final Set<String> highlights;
  final List<BoardArrow> arrows;

  /// UCI of the move that led here (tinted like the live board).
  final String? lastMove;
  final bool flipped;

  @override
  Widget build(BuildContext context) {
    final board = ch.Chess();
    if (!board.load(fen)) board.reset();
    final moved = lastMove == null || lastMove!.length < 4
        ? const <String>{}
        : {lastMove!.substring(0, 2), lastMove!.substring(2, 4)};
    return AspectRatio(
      aspectRatio: 1,
      child: PxBox(
        fill: PixelPalette.ink,
        padding: const EdgeInsets.all(Px.border * 2),
        child: LayoutBuilder(
          builder: (context, c) {
            final sq = c.maxWidth / 8;
            return Stack(
              children: [
                for (var row = 0; row < 8; row++)
                  for (var col = 0; col < 8; col++)
                    _square(board, row, col, sq, moved),
                if (arrows.isNotEmpty)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: ArrowPainter(
                          geo: BoardGeometry(
                            side: c.maxWidth,
                            whiteBottom: !flipped,
                          ),
                          arrows: arrows,
                          occupied: occupiedSquares(board),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _square(
    ch.Chess board,
    int row,
    int col,
    double sq,
    Set<String> moved,
  ) {
    final file = flipped ? 7 - col : col;
    final rank = flipped ? row + 1 : 8 - row;
    final name = '${String.fromCharCode(97 + file)}$rank';
    final light = (file + rank) % 2 == 0;
    var bg = light ? AppColors.boardLight : AppColors.boardDark;
    if (moved.contains(name)) {
      bg = Color.alphaBlend(AppColors.boardLastMove, bg);
    }
    if (highlights.contains(name)) {
      bg = Color.alphaBlend(AppColors.boardKeyword, bg);
    }
    final p = board.get(name);
    final sprite = p == null
        ? null
        : '${p.color == ch.Color.WHITE ? 'w' : 'b'}${p.type.name.toUpperCase()}';
    return Positioned(
      left: col * sq,
      top: row * sq,
      width: sq,
      height: sq,
      child: ColoredBox(
        color: bg,
        child: sprite == null
            ? null
            : Center(child: PxSprite(sprite, size: sq * 0.9)),
      ),
    );
  }
}
