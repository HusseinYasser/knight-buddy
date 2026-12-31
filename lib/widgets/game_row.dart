import 'package:material_ui/material_ui.dart';

import '../models/chesscom_game.dart';
import '../theme.dart';
import 'motion.dart';
import 'skeleton.dart';
import '../look.dart';
import 'look_card.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Dec 17" for dates in the current year, "Dec 17, 2025" otherwise.
String shortDate(DateTime date, {DateTime? now}) {
  final d = date.toLocal();
  final base = '${_months[d.month - 1]} ${d.day}';
  return d.year == (now ?? DateTime.now()).year ? base : '$base, ${d.year}';
}

/// A win / loss / draw pill.
class ResultChip extends StatelessWidget {
  const ResultChip(this.outcome, {super.key});

  /// Null for a game without a result (aborted).
  final GameOutcome? outcome;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (outcome) {
      GameOutcome.win => ('Win', Palette.win),
      GameOutcome.loss => ('Loss', Palette.loss),
      GameOutcome.draw => ('Draw', Palette.draw),
      null => ('None', Palette.textMuted),
    };
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(
        vertical: Space.xs + 1,
        horizontal: 3,
      ),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      // With very large text the word fills the chip, never breaks in two.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: Type.caption,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// One finished chess.com game: result, opponent and when/how it was played.
class GameRow extends StatelessWidget {
  const GameRow({
    super.key,
    required this.game,
    required this.username,
    required this.onTap,
  });

  final ChessComGame game;
  final String username;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rating = game.opponentRatingOf(username);
    return PressScale(
      child: LookCard(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.md,
            ),
            child: Row(
              children: [
                ResultChip(game.outcomeFor(username)),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'vs ${game.opponentOf(username)}'
                        '${rating != null ? ' ($rating)' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: Type.body,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${game.timeClass} • ${game.timeControlLabel} • '
                        '${shortDate(game.endTime)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Palette.textMuted,
                        ),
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

/// A placeholder with the shape of a [GameRow], for while games load.
class GameRowSkeleton extends StatelessWidget {
  const GameRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.md),
    decoration: ShapeDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      shape: look.cardShape,
    ),
    child: Row(
      children: [
        Skeleton(width: 52, height: 24),
        SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 140, height: 14),
              SizedBox(height: Space.sm),
              Skeleton(width: 96, height: 11),
            ],
          ),
        ),
      ],
    ),
  );
}
