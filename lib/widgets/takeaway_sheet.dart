import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../learning/game_takeaway.dart';
import '../look.dart';
import '../theme.dart';
import 'coach_avatar.dart';
import 'look_card.dart';
import 'san_text.dart';

/// The end of a review: the coach's lesson from the game, the move that
/// shows it, and practice.
class TakeawaySheet extends StatelessWidget {
  const TakeawaySheet({
    super.key,
    required this.takeaway,
    required this.mover,
    this.player,
    this.moveLabel,
    this.moveText,
    this.onShowMove,
    this.puzzles = 0,
    this.onPractice,
  });

  final GameTakeaway takeaway;

  /// The side the lesson is for.
  final Side mover;

  /// Their name, so a flipped board is never mistaken for one's own lesson.
  final String? player;

  /// "16. Qxg7", and what was wrong with it.
  final String? moveLabel;
  final String? moveText;
  final VoidCallback? onShowMove;

  /// How many puzzles [onPractice] opens.
  final int puzzles;
  final VoidCallback? onPractice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    // Until the sheet is up, a second quick tap must not press what slides in
    // under the finger.
    final opening = ModalRoute.of(context)?.animation;
    final content = SafeArea(
      child: SingleChildScrollView(
        key: const Key('takeaway'),
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.xs,
          Space.lg,
          Space.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CoachAvatar(
                  mood: takeaway.example == null && !takeaway.tooShort
                      ? CoachMood.celebrating
                      : CoachMood.normal,
                  size: 64,
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (player case final name?)
                        Text(
                          'For $name',
                          key: const Key('takeaway-player'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      Text(
                        takeaway.title,
                        key: const Key('takeaway-title'),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        takeaway.text,
                        key: const Key('takeaway-text'),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (moveLabel case final label?) ...[
              const SizedBox(height: Space.lg),
              LookCard(
                child: Semantics(
                  button: true,
                  child: InkWell(
                    key: const Key('takeaway-move'),
                    onTap: onShowMove,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  takeaway.mistakes == 0
                                      ? 'The move'
                                      : identical(
                                          takeaway.example,
                                          takeaway.costliest,
                                        )
                                      ? 'Most costly move'
                                      : 'For example',
                                  style: muted,
                                ),
                                SanText(
                                  label,
                                  mover: mover,
                                  // Not the comic font: it writes e5 as E5.
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (moveText case final text?)
                                  SanText(
                                    text,
                                    mover: mover,
                                    textKey: const Key('takeaway-why'),
                                    style: muted,
                                  ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: look.muted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (onPractice != null && puzzles > 0) ...[
              const SizedBox(height: Space.lg),
              FilledButton.icon(
                key: const Key('takeaway-practice'),
                onPressed: onPractice,
                icon: const Icon(Icons.extension_rounded),
                label: Text(
                  puzzles == 1
                      ? 'Practice 1 position from this game'
                      : 'Practice $puzzles positions from this game',
                ),
              ),
            ],
          ],
        ),
      ),
    );
    if (opening == null) return content;
    return AnimatedBuilder(
      animation: opening,
      builder: (_, child) =>
          AbsorbPointer(absorbing: !opening.isCompleted, child: child),
      child: content,
    );
  }
}
