import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../analysis/explore_controller.dart';
import '../../analysis/game_analysis_controller.dart';
import '../../coach/move_caption.dart';
import '../../models/parsed_game.dart';
import '../../widgets/coach_dialogue.dart';
import 'review_words.dart';

/// The coach: a face with a speech bubble about the move on the board.
class ReviewCoach extends StatelessWidget {
  const ReviewCoach({
    super.key,
    required this.game,
    required this.analysis,
    required this.index,
    required this.you,
    required this.isPuzzle,
    this.note,
    this.height,
  });

  final ParsedGame game;
  final GameAnalysisController analysis;

  /// The half-move on the board (0 = the start position).
  final int index;

  /// The side at the bottom of the board, the one the coach talks to.
  final Side you;
  final bool isPuzzle;

  /// Something to know about the game, said at its start: why it is not in the
  /// profile.
  final String? note;

  /// See [CoachDialogue.height].
  final double? height;

  @override
  Widget build(BuildContext context) {
    final review = index > 0 ? analysis.reviews[index] : null;
    return CoachDialogue(
      height: height,
      moveLabel: index == 0 ? 'Start position' : game.labelOf(index),
      hint: isPuzzle
          ? 'Step through with the arrows, or move any piece to try an idea.'
          : [
              'Step through the game with the arrows, or tap a move above.',
              ?note,
            ].join(' '),
      review: review,
      bestSan: review == null
          ? null
          : bestSanIfDifferent(review, analysis.evals[index - 1], game),
      caption: index > 0
          ? captionFor(game, analysis, ply: index, you: you)
          : null,
      yourMove: review == null || review.mover == you,
      mover: review?.mover ?? game.moverOf(index),
    );
  }
}

/// The coach in a line: the verdict on the move tried, or what to do at its
/// start, or how the line ended.
class ExploreCoach extends StatelessWidget {
  const ExploreCoach({
    super.key,
    required this.controller,
    required this.you,
    this.height,
  });

  final ExploreController controller;
  final Side you;

  /// See [CoachDialogue.height].
  final double? height;

  @override
  Widget build(BuildContext context) {
    final ex = controller;
    final review = ex.review;
    final line = ex.lineGame;
    final p = ex.cursor == 0 ? null : line.plies[ex.ply - 1];
    var caption = p == null
        ? null
        : MoveCaptioner(you: you).forPly(
            game: line,
            evals: ex.lineEvals,
            ply: ex.ply,
            review: review,
          );
    final over = ex.gameOver;
    if (over != null) caption = MoveCaption(over, CaptionTone.neutral);
    final before = p == null ? null : ex.lineEvals[ex.ply - 1];
    final byEngine = ex.cursor > 0 && ex.line[ex.cursor - 1].byEngine;
    return CoachDialogue(
      height: height,
      moveLabel: p == null
          ? 'Your line'
          : byEngine
          ? "Engine's reply: ${line.labelOf(ex.ply)}"
          : line.labelOf(ex.ply),
      hint: ex.engineError != null
          ? 'Engine not available. You can still move the pieces.'
          : 'Move a piece to try your idea.',
      review: review,
      bestSan: review == null || before == null
          ? null
          : bestSanIfDifferent(review, before, line),
      caption: caption,
      yourMove: review == null || review.mover == you,
      mover: review?.mover ?? (p == null ? Side.white : line.moverOf(p.ply)),
    );
  }
}
