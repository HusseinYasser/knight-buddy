import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show PieceKind;
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart' show MoveMark;
import '../theme.dart';
import 'move_badge.dart';
import 'piece_style.dart';
import '../look.dart';

/// What the "next" button jumps between.
enum ReviewFilter {
  mistakes(
    'Mistakes',
    'mistakes',
    'Next mistake',
    'Previous mistake',
    MoveMark.mistake,
  ),
  misses('Misses', 'misses', 'Next miss', 'Previous miss', MoveMark.miss),
  great(
    'Great moves',
    'great moves',
    'Next great move',
    'Previous great move',
    MoveMark.great,
  ),
  good(
    'Good moves',
    'good moves',
    'Next good move',
    'Previous good move',
    MoveMark.excellent,
  );

  const ReviewFilter(
    this.label,
    this.noun,
    this.nextLabel,
    this.previousLabel,
    this.mark,
  );

  /// The badge on the chip.
  final MoveMark mark;

  /// Chip text.
  final String label;

  /// For sentences like "No mistakes found".
  final String noun;

  /// The big button's text.
  final String nextLabel;

  /// The Options sheet's "previous" row.
  final String previousLabel;
}

/// Where we are in the list of flagged moves: "1 of 3", "No mistakes found".
String flagCounterText({
  required ReviewFilter filter,
  required int total,
  required int position,
  required bool analyzing,
  bool failed = false,
}) => total > 0
    ? '$position of $total'
    : analyzing
    ? 'Analyzing…'
    : failed
    ? 'Not analyzed'
    : 'No ${filter.noun} found';

/// The contents of the Options sheet: what to look for, and the shortcuts to
/// the first and last move.
class ReviewOptions extends StatelessWidget {
  const ReviewOptions({
    super.key,
    required this.engineSummary,
    this.note,
    required this.filter,
    required this.bothSides,
    required this.onFilter,
    required this.onBothSides,
    required this.onPrevious,
    required this.onFirst,
    required this.onLast,
  });

  /// What the engine thinks of the position on the board.
  final String engineSummary;

  /// Why the game is not in the profile. The coach says it at the start; here
  /// it can always be found.
  final String? note;
  final ReviewFilter filter;
  final bool bothSides;
  final ValueChanged<ReviewFilter> onFilter;
  final ValueChanged<bool> onBothSides;

  /// Jump to the previous flagged move; null when there is none.
  final VoidCallback? onPrevious;
  final VoidCallback onFirst;
  final VoidCallback onLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Scrolls, so it still works on a short screen (e.g. landscape).
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.xs,
        Space.lg,
        Space.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            engineSummary,
            key: const Key('engine-summary'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (note case final note?) ...[
            const SizedBox(height: Space.xs),
            Text(
              note,
              key: const Key('options-note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text('Look for', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final f in ReviewFilter.values)
                ChoiceChip(
                  key: Key('filter-${f.name}'),
                  avatar: ExcludeSemantics(child: MoveBadge(f.mark, size: 18)),
                  showCheckmark: false,
                  label: Text(f.label),
                  selected: filter == f,
                  onSelected: (_) => onFilter(f),
                ),
              FilterChip(
                key: const Key('filter-both'),
                label: const Text('Both sides'),
                selected: bothSides,
                onSelected: onBothSides,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          ListTile(
            key: const Key('prev-flag'),
            contentPadding: EdgeInsets.zero,
            enabled: onPrevious != null,
            leading: const Icon(Icons.keyboard_arrow_up),
            title: Text(filter.previousLabel),
            onTap: onPrevious,
          ),
          ListTile(
            key: const Key('first'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.first_page),
            title: const Text('Go to the first move'),
            onTap: onFirst,
          ),
          ListTile(
            key: const Key('last'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.last_page),
            title: const Text('Go to the last move'),
            onTap: onLast,
          ),
          const SizedBox(height: Space.md),
          Text('Pieces', style: theme.textTheme.titleSmall),
          const SizedBox(height: Space.sm),
          const PieceSetPicker(),
        ],
      ),
    );
  }
}

/// A row of previews (a white knight in each set) to pick the piece set from.
class PieceSetPicker extends StatelessWidget {
  const PieceSetPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<PieceSet>(
      valueListenable: pieceSetNotifier,
      builder: (context, current, _) => Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final set in offeredPieceSets)
            InkWell(
              key: Key('piece-set-${set.name}'),
              borderRadius: BorderRadius.circular(Radii.md),
              onTap: () => choosePieceSet(set),
              child: Container(
                width: 64,
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                decoration: BoxDecoration(
                  color: look.boardDark,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(
                    width: 2,
                    color: set == current
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final kind in [
                          PieceKind.whiteKnight,
                          PieceKind.blackKnight,
                        ])
                          Image(
                            image: set.assets[kind]!,
                            width: 26,
                            height: 26,
                          ),
                      ],
                    ),
                    Text(
                      set == PieceSet.cburnett ? 'Cburnett' : set.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: look.text),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
