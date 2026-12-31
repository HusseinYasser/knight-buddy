import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle_queue.dart';
import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/motion.dart';
import '../../look.dart';
import 'open_puzzle_solver.dart';

/// The green card with the coach, how many puzzles there are, and the button.
class TrainCard extends StatelessWidget {
  const TrainCard({
    super.key,
    required this.total,
    required this.counts,
    required this.onTrain,
  });

  final int total;
  final QueueCounts counts;
  final VoidCallback onTrain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waiting = counts.total;
    final status = waiting == 0
        ? 'All caught up. You can practice them again whenever you like.'
        : [
            if (counts.due > 0) '${counts.due} due again',
            if (counts.fresh > 0) '${counts.fresh} new',
          ].join(' · ');
    final label = waiting == 0
        ? 'Practice again'
        : 'Train now (${waiting < sessionSize ? waiting : sessionSize})';
    return Container(
      key: const Key('puzzles-train-card'),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.card + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Brand.green, Brand.greenDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Train on your mistakes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      '$total ${total == 1 ? 'puzzle' : 'puzzles'} from your '
                      'own games',
                      key: const Key('puzzles-total'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: look.onAccent.withValues(alpha: 0.88),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      key: const Key('puzzles-status'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: look.onAccent.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              const CoachAvatar(size: 84, mood: CoachMood.thinking),
            ],
          ),
          const SizedBox(height: Space.lg),
          PressScale(
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                key: const Key('puzzles-train'),
                onPressed: onTrain,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Brand.greenDeep,
                  shape: look.buttonShape,
                  textStyle: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: Type.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.extension_rounded),
                label: Text(label),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
