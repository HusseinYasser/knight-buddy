import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'coach_avatar.dart';
import 'coach_dialogue.dart';
import 'san_text.dart';

/// The coach standing next to a speech bubble with [text] in it, for screens
/// where the coach talks without a move to explain (the puzzle trainer).
///
/// It always takes the same [boxHeight], so what is above and below it never
/// moves; long text is cut after [maxLines].
class CoachSays extends StatelessWidget {
  const CoachSays({
    super.key,
    required this.text,
    this.mood = CoachMood.normal,
    this.title,
    this.maxLines = 3,
    this.boxHeight = height,
    this.mover = Side.white,
    this.movesInTurn = false,
  });

  static const height = 76.0;

  /// The height it takes; more than [height] for longer texts.
  final double boxHeight;

  final String text;
  final CoachMood mood;

  /// A bold first line, such as "Solved!".
  final String? title;
  final int maxLines;

  /// Whose pieces the icons of the moves in [text] show.
  final Side mover;

  /// True when [text] is a line of moves of both sides in turn, starting with
  /// [mover] ("1. e4 e5 2. Nf3").
  final bool movesInTurn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      key: const Key('coach-says'),
      height: boxHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          CoachFigure(mood: mood, size: 66),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: CustomPaint(
                painter: CoachBubblePainter(color: CoachDialogue.bubbleColor),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CoachBubblePainter.tailWidth + Space.md,
                    Space.sm,
                    Space.md,
                    Space.sm,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Text(
                          title!,
                          key: const Key('coach-says-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: CoachDialogue.ink,
                            fontSize: 13,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (movesInTurn)
                        SanText.alternating(
                          text,
                          mover: mover,
                          textKey: const Key('coach-says-text'),
                          maxLines: title == null ? maxLines : maxLines - 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: CoachDialogue.ink,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        )
                      else
                        SanText(
                          text,
                          mover: mover,
                          textKey: const Key('coach-says-text'),
                          maxLines: title == null ? maxLines : maxLines - 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: CoachDialogue.ink,
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
