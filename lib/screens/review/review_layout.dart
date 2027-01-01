import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../widgets/coach_dialogue.dart';
import '../../widgets/move_strip.dart';
import '../../theme.dart';
import '../../widgets/player_card.dart';
import '../viewer_layout.dart';
import 'review_bar.dart';

/// The slot of the evaluation bar; the bar itself is thinner.
const reviewEvalHeight = 14.0;

/// Puts the parts of a review together: one column on an upright phone, the
/// board beside the rest on its side.
///
/// Every part has a fixed height, so the board sits in the same place on every
/// move.
class ReviewLayout extends StatelessWidget {
  const ReviewLayout({
    super.key,
    required this.moves,
    required this.evalBar,
    required this.coach,
    required this.top,
    required this.board,
    required this.bottom,
    required this.status,
    required this.toolbar,
  });

  /// The strip of moves.
  final Widget moves;
  final Widget evalBar;

  /// Builds the coach at the height it is given, the same for every move.
  final Widget Function(double height) coach;

  /// The player above the board, and the one below.
  /// They are built at the height they are given.
  final Widget Function(double height) top;
  final Widget Function(double height) bottom;

  /// Builds the board at the size it is given.
  final Widget Function(double size) board;

  /// How far the engine is.
  final Widget status;
  final Widget toolbar;

  /// The strip and the toolbar change when a line starts or ends. The key keeps
  /// what is between them as it is, so the board can slide the first move.
  static const _middle = ValueKey('review-middle');

  /// The parts of the upright layout at their usual size. What is left over is
  /// shared between the board and the gaps.
  static double _fixed(BuildContext context) =>
      MoveStrip.height +
      Space.xs +
      reviewEvalHeight +
      CoachDialogue.minHeightFor(context) +
      2 * PlayerCard.avatarHeight +
      reviewBarHeight +
      reviewBarLift +
      MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth > constraints.maxHeight * 1.15
        ? _sideways(context, constraints)
        : _upright(context, constraints),
  );

  Widget _sideways(BuildContext context, BoxConstraints constraints) {
    // Board on the left at full height, everything else beside it.
    // (A low screen gets a small board, never a cut-off one.)
    // The phone's own bar stays clear, as below the buttons.
    final bar = MediaQuery.paddingOf(context).bottom;
    final boardSize = math.max(
      100.0,
      math.min(
        constraints.maxHeight - bar - 2 * PlayerCard.avatarHeight,
        constraints.maxWidth * 0.55,
      ),
    );
    return Row(
      children: [
        SizedBox(
          // Room for a name beside a small board.
          width: math.max(200, boardSize),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              top(PlayerCard.avatarHeight),
              board(boardSize),
              bottom(PlayerCard.avatarHeight),
              SizedBox(height: bar),
            ],
          ),
        ),
        Expanded(
          child: Column(
            children: [
              moves,
              Expanded(
                key: _middle,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: Space.md),
                      evalBar,
                      const SizedBox(height: Space.md),
                      coach(CoachDialogue.fullHeightFor(context)),
                      status,
                    ],
                  ),
                ),
              ),
              toolbar,
            ],
          ),
        ),
      ],
    );
  }

  Widget _upright(BuildContext context, BoxConstraints constraints) {
    // Portrait: the board takes the full width unless the screen
    // is too short for that. The move list is pinned at the top and
    // the toolbar at the bottom; if the screen is still too short,
    // the part in between scrolls.
    ViewerMetrics metrics(double fixed) => computeViewerMetrics(
      width: constraints.maxWidth,
      height: constraints.maxHeight,
      fixed: fixed,
    );
    final fixed = _fixed(context);
    final boardSize = metrics(fixed).board;
    // The coach gets the room for a long message from the gaps, and where they
    // are at their smallest from the players' rows. Never from the board.
    final wanted =
        CoachDialogue.fullHeightFor(context) -
        CoachDialogue.minHeightFor(context);
    final spare = math.max(
      0.0,
      constraints.maxHeight - fixed - boardSize - minViewerGaps.total,
    );
    final fromGaps = math.min(wanted, spare).floorToDouble();
    final fromRows = math
        .min(
          (wanted - fromGaps) / 2,
          PlayerCard.avatarHeight - PlayerCard.minHeightFor(context),
        )
        .floorToDouble();
    final row = PlayerCard.avatarHeight - fromRows;
    final gaps = metrics(fixed + fromGaps).gaps;
    return Column(
      children: [
        moves,
        Expanded(
          key: _middle,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Space.xs),
                evalBar,
                SizedBox(height: gaps.evalCoach),
                coach(
                  CoachDialogue.minHeightFor(context) + fromGaps + 2 * fromRows,
                ),
                SizedBox(height: gaps.coachRow),
                top(row),
                SizedBox(height: gaps.rowBoard),
                Center(child: board(boardSize)),
                SizedBox(height: gaps.rowBoard),
                bottom(row),
                // The engine's progress lives in the gap
                // above the footer, so it never moves the
                // board.
                SizedBox(
                  height: gaps.rowFooter,
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: status),
                  ),
                ),
              ],
            ),
          ),
        ),
        toolbar,
      ],
    );
  }
}
