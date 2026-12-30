import 'package:material_ui/material_ui.dart';

import '../../analysis/explore_controller.dart';
import '../../models/parsed_game.dart';
import '../../widgets/move_strip.dart';
import '../../theme.dart';
import '../../look.dart';

/// The line's own moves, in place of the game's, with where it started.
class LineStrip extends StatelessWidget {
  const LineStrip({super.key, required this.game, required this.controller});

  /// The game the line leaves.
  final ParsedGame game;
  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final ex = controller;
    final number = game.moveNumberOf(ex.firstPly);
    return MoveStrip(
      stripKey: const Key('explore-strip'),
      game: ex.lineGame,
      current: ex.ply,
      reviews: ex.lineReviews,
      onTap: (ply) => ex.goTo(ply - ex.baseIndex),
      firstPly: ex.firstPly,
      keyPrefix: 'explore-move-',
      keyOffset: ex.baseIndex,
      leading: Padding(
        padding: const EdgeInsets.only(right: Space.sm),
        child: Text(
          'From move $number:',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontSize: 12,
            color: look.accentBright,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
