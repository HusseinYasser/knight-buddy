import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/game_profile.dart';
import '../../learning/profile_stats.dart';
import '../../theme.dart';

class TrendCard extends StatelessWidget {
  const TrendCard({super.key, required this.stats, required this.all});

  final ProfileStats stats;
  final List<GameProfile> all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trend = stats.trend;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: Palette.textMuted,
    );

    String perGame(double v) => v.toStringAsFixed(1);
    final Widget main;
    if (trend == null) {
      main = Text(
        'Analyze a few more games to see how you are doing: I need at least '
        '${ProfileStats.minTrendGames} from the last 7 days and '
        '${ProfileStats.minTrendGames} from before.',
        style: muted,
      );
    } else {
      final (icon, color, text) = trend.improving
          ? (
              Icons.trending_down_rounded,
              Palette.win,
              'Fewer big mistakes lately: ${perGame(trend.recentPerGame)} per '
                  'game this week, down from ${perGame(trend.earlierPerGame)} '
                  'before.',
            )
          : trend.slipping
          ? (
              Icons.trending_up_rounded,
              Palette.loss,
              'More big mistakes lately: ${perGame(trend.recentPerGame)} per '
                  'game this week, up from ${perGame(trend.earlierPerGame)} '
                  'before.',
            )
          : (
              Icons.trending_flat_rounded,
              Palette.textMuted,
              'About the same as before: ${perGame(trend.recentPerGame)} big '
                  'mistakes per game this week, ${perGame(trend.earlierPerGame)} '
                  'before.',
            );
      main = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: Space.md),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      );
    }

    // The most common pattern in the last 10 games, when it is not the one
    // that tops the whole profile.
    final latest = all.length > 10
        ? ProfileStats.compute(all, lastGames: 10).top(1)
        : const <TagCount>[];
    final overall = stats.top(1);
    final shifted =
        latest.isNotEmpty &&
        overall.isNotEmpty &&
        latest.first.tag != overall.first.tag;

    return SectionCard(
      key: const Key('profile-trend'),
      title: 'Recent trend',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          main,
          if (shifted) ...[
            const SizedBox(height: Space.md),
            Text(
              'In your last 10 games: ${latest.first.tag.label.toLowerCase()} '
              'came up most.',
              key: const Key('profile-latest'),
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}
