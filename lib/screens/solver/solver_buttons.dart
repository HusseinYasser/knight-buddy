import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/button_styles.dart';

/// The buttons while a puzzle is being solved.
class HelpButtons extends StatelessWidget {
  const HelpButtons({
    super.key,
    required this.height,
    required this.onHint,
    required this.onSolution,
  });

  final double height;
  final VoidCallback? onHint;
  final VoidCallback? onSolution;

  @override
  Widget build(BuildContext context) {
    final style = quietButtonStyle(height: height);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('puzzle-hint'),
            onPressed: onHint,
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
            label: const Text('Hint'),
            style: style,
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('puzzle-solution'),
            onPressed: onSolution,
            icon: const Icon(Icons.visibility_outlined, size: 20),
            label: const Text('Show solution'),
            style: style,
          ),
        ),
      ],
    );
  }
}

/// The buttons once a puzzle is over.
class DoneButtons extends StatelessWidget {
  const DoneButtons({
    super.key,
    required this.height,
    required this.onOpenGame,
    required this.canAnalyze,
    required this.onAnalyze,
    required this.onNext,
    required this.last,
  });

  final double height;

  /// Null when the puzzle is not from a known game.
  final VoidCallback? onOpenGame;
  final bool canAnalyze;

  /// Null while the solution is still being played.
  final VoidCallback? onAnalyze;
  final VoidCallback onNext;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final slim = quietButtonStyle(height: height).copyWith(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: Space.sm),
      ),
    );
    Widget fit(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text));
    return Row(
      children: [
        if (onOpenGame != null) ...[
          Expanded(
            flex: 3,
            child: Tooltip(
              message: 'See the game this came from',
              child: OutlinedButton(
                key: const Key('puzzle-open-game'),
                onPressed: onOpenGame,
                style: slim,
                child: fit('See game'),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
        ],
        if (canAnalyze) ...[
          Expanded(
            flex: 3,
            child: OutlinedButton(
              key: const Key('puzzle-analyze'),
              onPressed: onAnalyze,
              style: slim,
              child: fit('Analyze'),
            ),
          ),
          const SizedBox(width: Space.sm),
        ],
        Expanded(
          flex: 4,
          child: FilledButton(
            key: const Key('puzzle-next'),
            onPressed: onNext,
            style: mainButtonStyle(height: height).copyWith(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: Space.sm),
              ),
            ),
            child: fit(last ? 'Finish' : 'Next puzzle'),
          ),
        ),
      ],
    );
  }
}
