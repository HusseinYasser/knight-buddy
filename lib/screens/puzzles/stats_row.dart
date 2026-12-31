import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle_progress_store.dart';
import '../../theme.dart';
import '../../look.dart';

class StatsRow extends StatelessWidget {
  const StatsRow({super.key, required this.progress, required this.now});

  final PuzzleProgressStore progress;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final streak = progress.dayStreak(now);
    return Row(
      key: const Key('puzzles-stats'),
      children: [
        Expanded(
          child: _Stat(
            key: const Key('stat-solved'),
            value: '${progress.totalSolved}',
            label: 'Solved',
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: _Stat(
            key: const Key('stat-today'),
            value: '${progress.solvedToday(now)}',
            label: 'Today',
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: _Stat(
            key: const Key('stat-streak'),
            value: '$streak',
            label: streak == 1 ? 'Day streak' : 'Day streak',
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: tabularFigures,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
