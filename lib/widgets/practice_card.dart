import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../puzzles/puzzle.dart';
import '../theme.dart';
import 'look_hero.dart';
import 'motion.dart';
import 'puzzle_thumb.dart';

/// The first thing on Home: practice from the user's own mistakes, with the
/// position that comes first and how many are ready.
class PracticeCard extends StatelessWidget {
  const PracticeCard({
    super.key,
    required this.puzzle,
    required this.ready,
    required this.onTap,
  });

  final Puzzle puzzle;

  /// How many puzzles are ready in all (this one included).
  final int ready;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressScale(
      scale: 0.94,
      child: GestureDetector(
        key: const Key('practice-mistakes'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: ShapeDecoration(
            color: const Color(0xFFFFD23F),
            shape: look.cardShape,
          ),
          child: Row(
            children: [
              PuzzleThumb(puzzle: puzzle, size: 72),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Practice your\nmistakes',
                        style: LookHero.head(24, look.text),
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      '$ready ready',
                      key: const Key('practice-count'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: look.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow_rounded, color: look.text, size: 36),
            ],
          ),
        ),
      ),
    ),
  );
}
