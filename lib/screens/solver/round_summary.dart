import 'package:material_ui/material_ui.dart';

import '../../puzzles/puzzle.dart';
import '../../puzzles/puzzle_rounds.dart';
import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/button_styles.dart';

const _buttonHeight = 52.0;

/// The summary of one round of a library theme: how it went, how far the theme
/// is, and what comes next (another round, or the theme is used up).
class RoundSummary extends StatelessWidget {
  const RoundSummary({
    super.key,
    required this.rounds,
    required this.title,
    required this.round,
    required this.clean,
    required this.total,
    required this.next,
    required this.practised,
    required this.onStart,
  });

  final PuzzleRounds rounds;
  final String title;
  final int round;

  /// How many were solved at the first try.
  final int clean;
  final int total;

  /// The next round. Empty when nothing is left.
  final List<Puzzle> next;

  /// Puzzles already shown in "Practice again" rounds.
  final Set<String> practised;
  final void Function(List<Puzzle> batch, {bool practice}) onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ratio = total == 0 ? 0.0 : clean / total;
    final mood = ratio >= 0.8
        ? CoachMood.celebrating
        : ratio >= 0.5
        ? CoachMood.normal
        : CoachMood.thinking;
    final progress = rounds.progress();
    final exhausted = next.isEmpty;
    final again = exhausted
        ? rounds.again(practised, rounds.size)
        : const <Puzzle>[];
    final needed = total - clean;
    final muted = theme.textTheme.bodyLarge?.copyWith(color: Palette.textMuted);

    final main = mainButtonStyle(height: _buttonHeight, width: 240);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              key: const Key('round-summary'),
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CoachAvatar(size: 120, mood: mood),
                  const SizedBox(height: Space.lg),
                  Text(
                    'Round $round done',
                    key: const Key('round-title'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    '$clean of $total solved first try',
                    key: const Key('round-summary-text'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Palette.text,
                    ),
                  ),
                  if (needed > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Text(
                        needed == 1
                            ? '1 needed a second look'
                            : '$needed needed a second look',
                        key: const Key('round-retried'),
                        textAlign: TextAlign.center,
                        style: muted,
                      ),
                    ),
                  const SizedBox(height: Space.md),
                  Text(
                    '${progress.solved} of ${progress.total} '
                    '$title puzzles solved',
                    key: const Key('round-progress'),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  if (exhausted) ...[
                    const SizedBox(height: Space.sm),
                    Text(
                      rounds.exhaustedText,
                      key: const Key('round-exhausted'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Palette.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: Space.xl),
                  if (!exhausted) ...[
                    FilledButton(
                      key: const Key('round-next'),
                      onPressed: () => onStart(next),
                      style: main,
                      child: Text('Next ${next.length}'),
                    ),
                    const SizedBox(height: Space.sm),
                    TextButton(
                      key: const Key('round-stop'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Stop'),
                    ),
                  ] else ...[
                    if (again.isNotEmpty) ...[
                      FilledButton(
                        key: const Key('round-practise'),
                        onPressed: () => onStart(again, practice: true),
                        style: main,
                        child: const Text('Practice again'),
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                    OutlinedButton(
                      key: const Key('round-other-level'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: quietButtonStyle(
                        height: _buttonHeight,
                        width: 240,
                      ),
                      child: const Text('Try another level'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
