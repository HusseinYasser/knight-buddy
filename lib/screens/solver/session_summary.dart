import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../look.dart';

/// Closes a session: how many puzzles were solved, and the way back.
class SessionSummary extends StatelessWidget {
  const SessionSummary({
    super.key,
    required this.solved,
    required this.clean,
    required this.total,
    required this.doneLabel,
    this.onMore,
  });

  final int solved;

  /// How many of them without help.
  final int clean;
  final int total;
  final String doneLabel;

  /// Starts another session. Null when no puzzle is left.
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mood = solved == 0 ? CoachMood.normal : CoachMood.celebrating;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            key: const Key('puzzle-summary'),
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoachAvatar(size: 132, mood: mood),
                const SizedBox(height: Space.xl),
                Text(
                  'Session done',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  _text(),
                  key: const Key('puzzle-summary-text'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                if (clean < total) ...[
                  const SizedBox(height: Space.sm),
                  Text(
                    'The ones you struggled with will come back sooner.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: Space.xl),
                if (onMore != null) ...[
                  FilledButton(
                    key: const Key('puzzle-more'),
                    onPressed: onMore,
                    style: FilledButton.styleFrom(
                      backgroundColor: Brand.green,
                      foregroundColor: Brand.onGreen,
                      minimumSize: const Size(220, 52),
                      shape: look.buttonShape,
                    ),
                    child: const Text('Train more'),
                  ),
                  const SizedBox(height: Space.sm),
                  TextButton(
                    key: const Key('puzzle-done'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: Text(doneLabel),
                  ),
                ] else
                  FilledButton(
                    key: const Key('puzzle-done'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: Brand.green,
                      foregroundColor: Brand.onGreen,
                      minimumSize: const Size(220, 52),
                      shape: look.buttonShape,
                    ),
                    child: Text(doneLabel),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _text() {
    final base = 'You solved $solved of $total';
    if (clean == 0) return '$base.';
    if (clean == solved) return '$base without any help.';
    return '$base, $clean of them without help.';
  }
}
