import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/skeleton.dart';
import '../profile_screen.dart';
import '../../look.dart';

class PuzzlesLoading extends StatelessWidget {
  const PuzzlesLoading({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('puzzles-loading'),
    padding: EdgeInsets.all(Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Skeleton(width: 120, height: 24),
        SizedBox(height: Space.lg),
        Skeleton(height: 150, radius: Radii.card),
        SizedBox(height: Space.lg),
        Skeleton(height: 72, radius: Radii.card),
      ],
    ),
  );
}

class EmptyPuzzlesCard extends StatelessWidget {
  const EmptyPuzzlesCard({super.key, required this.hasGames});

  /// Games have been analysed, but none of their mistakes made a good puzzle.
  final bool hasGames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('puzzles-empty'),
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        children: [
          const CoachAvatar(size: 88, mood: CoachMood.thinking),
          const SizedBox(height: Space.md),
          Text(
            hasGames ? 'No puzzles yet' : 'Puzzles from your own mistakes',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            hasGames
                ? 'The games you analyzed had no mistake big enough to make a '
                      'good puzzle. Analyze more games and they will show up '
                      'here.'
                : 'Analyze a few of your games. Every serious mistake becomes '
                      'a puzzle here, so you can find what you missed.',
            key: const Key('puzzles-blurb'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              key: const Key('puzzles-analyze'),
              onPressed: () => openProfile(context),
              style: FilledButton.styleFrom(
                backgroundColor: Brand.green,
                foregroundColor: Brand.onGreen,
                shape: look.buttonShape,
                textStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: Type.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.insights_rounded),
              label: const Text('Analyze your games'),
            ),
          ),
        ],
      ),
    );
  }
}
