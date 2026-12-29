import 'package:material_ui/material_ui.dart';

import '../puzzles/puzzle.dart';
import '../theme.dart';
import 'motion.dart';
import 'puzzle_thumb.dart';
import 'look_card.dart';

/// The card on Home: one puzzle from the user's own games that is waiting,
/// with its position and a Solve button. Tapping it opens the puzzle.
class PuzzleOfTheDayCard extends StatelessWidget {
  const PuzzleOfTheDayCard({
    super.key,
    required this.puzzle,
    required this.waiting,
    required this.onTap,
  });

  final Puzzle puzzle;

  /// How many puzzles are waiting in all (this one included).
  final int waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final opponent = puzzle.opponent;
    final subtitle = puzzle.tags.isEmpty
        ? 'From your own games'
        : puzzle.tags.first.label;
    return PressScale(
      child: LookCard(
        key: const Key('puzzle-of-the-day'),
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Row(
              children: [
                PuzzleThumb(puzzle: puzzle, size: 76),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Puzzle from your games',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$subtitle'
                        '${opponent == null ? '' : ' · vs $opponent'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.md,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Brand.green,
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                            child: Text(
                              'Solve',
                              style: TextStyle(
                                color: Brand.onGreen,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (waiting > 1) ...[
                            const SizedBox(width: Space.sm),
                            Text(
                              '$waiting waiting',
                              key: const Key('puzzle-of-the-day-count'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Palette.textMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Palette.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
