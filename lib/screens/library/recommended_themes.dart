import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../puzzles/puzzle_theme.dart';
import '../../theme.dart';
import '../../widgets/motion.dart';
import '../../look.dart';
import 'start_library_session.dart';
import 'library_progress.dart';
import 'theme_badge.dart';
import 'library_label.dart';

class RecommendedThemes extends StatelessWidget {
  const RecommendedThemes({
    super.key,
    required this.session,
    required this.recommendations,
    required this.now,
  });

  final AppSession session;
  final List<ThemeRecommendation> recommendations;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final fromProfile = recommendations.any((r) => r.tag != null);
    return Column(
      key: const Key('library-recommended'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LibraryLabel('Recommended for you'),
        const SizedBox(height: Space.xs),
        Text(
          fromProfile
              ? 'Practice for the slips that show up most in your games.'
              : 'Good places to start. Analyze some of your games and '
                    'these will follow your own slips.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Palette.textMuted),
        ),
        const SizedBox(height: Space.md),
        for (var i = 0; i < recommendations.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          _RecommendationCard(
            recommendation: recommendations[i],
            progress: progressOn(session, recommendations[i].themes),
            startLabel: startLabel(
              progressOn(session, recommendations[i].themes),
              roundPreview(
                session,
                recommendations[i].themes.toSet(),
                null,
                now ?? DateTime.now(),
              ),
            ),
            onStart: () => startLibrarySession(
              context,
              themes: recommendations[i].themes.toSet(),
              title: recommendations[i].title,
              now: now,
            ),
          ),
        ],
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.progress,
    required this.startLabel,
    required this.onStart,
  });

  final ThemeRecommendation recommendation;
  final ({int solved, int total}) progress;

  /// "Start 10", "Continue" or "Practise".
  final String startLabel;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = recommendation.tag;
    final n = recommendation.count;
    final times = n == 1 ? 'once' : '$n times';
    // Say the slip by its own name only when that adds something.
    final sameName =
        tag?.label.toLowerCase() == recommendation.title.toLowerCase();
    final why = tag == null
        ? 'A good place to start'
        : sameName
        ? 'Came up $times in your games'
        : '${tag.label}: $times in your games';
    final blurb = PuzzleThemes.byName(recommendation.themes.first)?.blurb;
    return Container(
      key: Key('recommended-${recommendation.key}'),
      padding: const EdgeInsets.all(Space.md),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Row(
        children: [
          ThemeBadge(name: recommendation.key, size: 48),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recommendation.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tag == null ? Palette.textMuted : Palette.text,
                  ),
                ),
                if (tag == null && blurb != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    blurb,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  countLine(progress),
                  key: Key('recommended-solved-${recommendation.key}'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          PressScale(
            child: FilledButton(
              key: Key('recommended-start-${recommendation.key}'),
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: Brand.green,
                foregroundColor: Brand.onGreen,
                minimumSize: const Size(68, 44),
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                shape: look.buttonShape,
                textStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(startLabel),
            ),
          ),
        ],
      ),
    );
  }
}
