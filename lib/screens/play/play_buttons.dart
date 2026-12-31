import 'package:material_ui/material_ui.dart';

import '../../play/coach_game_controller.dart';
import '../../theme.dart';
import '../../widgets/button_styles.dart';

/// The two buttons under a game against the coach. They change once the game
/// is over, or when the engine has stopped.
class PlayButtons extends StatelessWidget {
  const PlayButtons({
    super.key,
    required this.game,
    required this.height,
    required this.onReview,
    required this.onAgain,
    required this.onTakeBack,
    required this.onResign,
  });

  final CoachGameController game;
  final double height;
  final VoidCallback onReview;
  final VoidCallback onAgain;
  final VoidCallback onTakeBack;
  final VoidCallback onResign;

  @override
  Widget build(BuildContext context) {
    final quiet = quietButtonStyle(height: height);
    final main = mainButtonStyle(height: height);
    final Widget left;
    final Widget right;
    if (game.isOver) {
      left = OutlinedButton(
        key: const Key('coach-review'),
        onPressed: game.plies.isEmpty ? null : onReview,
        style: quiet,
        child: const Text('Review game'),
      );
      right = FilledButton(
        key: const Key('coach-again'),
        onPressed: onAgain,
        style: main,
        child: const Text('Play again'),
      );
    } else {
      left = OutlinedButton.icon(
        key: const Key('coach-take-back'),
        onPressed: game.canTakeBack ? onTakeBack : null,
        icon: const Icon(Icons.undo_rounded, size: 20),
        label: const Text('Take back'),
        style: quiet,
      );
      right = game.status == CoachGameStatus.engineFailed
          ? FilledButton(
              key: const Key('coach-retry'),
              onPressed: game.retry,
              style: main,
              child: const Text('Try again'),
            )
          : OutlinedButton.icon(
              key: const Key('coach-resign'),
              onPressed: onResign,
              icon: const Icon(Icons.flag_outlined, size: 20),
              label: const Text('Resign'),
              style: quiet,
            );
    }
    return Row(
      children: [
        Expanded(child: left),
        const SizedBox(width: Space.md),
        Expanded(child: right),
      ],
    );
  }
}
