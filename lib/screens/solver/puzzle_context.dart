import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle.dart';
import '../../puzzles/puzzle_theme.dart';
import '../../theme.dart';
import '../../widgets/san_text.dart';
import '../../look.dart';

/// The line under the board: which game the puzzle is from, or how hard it is.
class PuzzleContext extends StatelessWidget {
  const PuzzleContext({super.key, required this.puzzle, required this.done});

  final Puzzle puzzle;

  /// Whether it is over, so nothing gives the answer away any more.
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return puzzle.source == PuzzleSource.library
        ? _library(theme)
        : SanText(
            _own(),
            mover: puzzle.side,
            textKey: const Key('puzzle-context'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          );
  }

  String _moveLabel(int ply) => 'move ${(ply + 1) ~/ 2}';

  String _own() {
    final p = puzzle;
    if (p.source != PuzzleSource.own) return '';
    final who = p.opponent == null ? '' : ' vs ${p.opponent}';
    if (!done) {
      return p.ply == null
          ? 'From one of your games'
          : 'From your game$who, ${_moveLabel(p.ply!)}';
    }
    final san = p.playedSan;
    final verdict = p.verdict;
    if (san == null) return 'This is where the game went wrong.';
    return 'In the game you played $san'
        '${verdict == null ? '' : ', a $verdict'}.';
  }

  /// A library puzzle's rating, and, once it is over, what it was about (the
  /// themes would give the answer away before).
  Widget _library(ThemeData theme) {
    final rating = puzzle.rating;
    final muted = theme.textTheme.bodySmall?.copyWith(color: Palette.textMuted);
    final label = Text(
      rating == null ? 'Library puzzle' : 'Rated $rating',
      key: const Key('puzzle-context'),
      style: muted,
    );
    if (!done) return label;
    final names = [
      for (final t in puzzle.themes)
        if (PuzzleThemes.byName(t) != null) PuzzleThemes.byName(t)!,
    ].take(3).toList();
    return SingleChildScrollView(
      key: const Key('puzzle-themes'),
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          for (final t in names) ...[
            const SizedBox(width: Space.sm),
            Container(
              key: Key('puzzle-theme-${t.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: look.cardHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                t.label,
                style: TextStyle(
                  color: look.text,
                  fontSize: Type.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
