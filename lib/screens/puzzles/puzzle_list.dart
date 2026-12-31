import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle.dart';
import '../../puzzles/puzzle_progress_store.dart';
import '../../look.dart';
import '../../theme.dart';
import '../../widgets/puzzle_thumb.dart';
import '../../widgets/look_card.dart';
import 'open_puzzle_solver.dart';

class PuzzleList extends StatelessWidget {
  const PuzzleList({
    super.key,
    required this.puzzles,
    required this.progress,
    required this.now,
  });

  final List<Puzzle> puzzles;
  final PuzzleProgressStore progress;
  final DateTime now;

  static const shown = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = puzzles.take(shown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FROM YOUR GAMES',
          style: theme.textTheme.labelSmall?.copyWith(
            color: Palette.textMuted,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.md),
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          _PuzzleRow(
            puzzle: list[i],
            state: progress.progressOf(list[i].id),
            now: now,
            onTap: () => openPuzzleSolver(context, [list[i]]),
          ),
        ],
        if (puzzles.length > shown)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(
              '${puzzles.length - shown} older puzzles are in your training.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}

class _PuzzleRow extends StatelessWidget {
  const _PuzzleRow({
    required this.puzzle,
    required this.state,
    required this.now,
    required this.onTap,
  });

  final Puzzle puzzle;
  final PuzzleProgress state;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = puzzle.tags.isEmpty ? null : puzzle.tags.first;
    final ply = puzzle.ply;
    final opponent = puzzle.opponent;
    final detail = [
      if (opponent != null) 'vs $opponent',
      if (ply != null) 'move ${(ply + 1) ~/ 2}',
    ].join(' · ');
    return LookCard(
      key: Key('puzzle-row-${puzzle.id}'),
      color: theme.colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(Radii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.sm + 2),
          child: Row(
            children: [
              PuzzleThumb(puzzle: puzzle, size: 56),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag?.label ?? 'From your game',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Palette.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              _StatusChip(state: state, now: now),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.state, required this.now});

  final PuzzleProgress state;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color color;
    if (state.isNew) {
      text = 'New';
      color = Palette.win;
    } else if (state.isDue(now)) {
      text = 'Due';
      color = look.cautionText;
    } else {
      text = state.solved ? 'Solved' : 'Later';
      color = Palette.textMuted;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: Type.caption,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
