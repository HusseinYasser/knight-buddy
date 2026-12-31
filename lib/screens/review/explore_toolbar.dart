import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../analysis/explore_controller.dart';
import '../../widgets/next_flag_button.dart';
import 'review_bar.dart';

/// The bar in a line: back to the game, the engine's move, whether the engine
/// answers, and back/forward inside the line.
class ExploreToolbar extends StatelessWidget {
  const ExploreToolbar({
    super.key,
    required this.controller,
    required this.replies,
    required this.isPuzzle,
    required this.onBackToGame,
    required this.onToggleReplies,
  });

  final ExploreController controller;

  /// The engine answers each move.
  final bool replies;
  final bool isPuzzle;
  final VoidCallback onBackToGame;
  final VoidCallback onToggleReplies;

  @override
  Widget build(BuildContext context) {
    final ex = controller;
    final best = ex.bestMove;
    final bestSan = best == null ? null : ex.position.makeSan(best).$2;
    return ReviewBar(
      children: [
        Expanded(
          flex: 3,
          child: ReviewBarButton(
            key: const Key('explore-back-to-game'),
            icon: Icons.keyboard_return_rounded,
            label: isPuzzle ? 'To puzzle' : 'To game',
            onTap: onBackToGame,
          ),
        ),
        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: NextFlagButton(
              key: const Key('explore-play-best'),
              icon: Icons.bolt_rounded,
              label: 'Play best',
              counterKey: const Key('explore-best-move'),
              counter:
                  bestSan ??
                  (ex.gameOver != null
                      ? 'Game over'
                      : ex.engineError != null
                      ? 'No engine'
                      : 'Thinking...'),
              onPressed: best == null || ex.replyPending
                  ? null
                  : () {
                      if (ex.playBest()) {
                        HapticFeedback.selectionClick();
                      }
                    },
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: ReviewBarButton(
            key: const Key('explore-engine-replies'),
            icon: replies ? Icons.smart_toy_rounded : Icons.smart_toy_outlined,
            label: replies ? 'Replies on' : 'Replies off',
            active: replies,
            onTap: onToggleReplies,
          ),
        ),
        Expanded(
          flex: 2,
          child: ReviewBarButton(
            key: const Key('explore-prev'),
            icon: Icons.arrow_back_ios_new_rounded,
            label: 'Back',
            onTap: ex.cursor > 0 ? ex.back : null,
          ),
        ),
        Expanded(
          flex: 2,
          child: ReviewBarButton(
            key: const Key('explore-next'),
            icon: Icons.arrow_forward_ios_rounded,
            label: 'Fwd',
            onTap: ex.cursor < ex.line.length ? ex.forward : null,
          ),
        ),
      ],
    );
  }
}
