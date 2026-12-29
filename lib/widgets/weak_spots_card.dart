import 'package:material_ui/material_ui.dart';

import '../learning/profile_stats.dart';
import '../theme.dart';
import 'motion.dart';
import 'stat_bar_row.dart';
import 'look_card.dart';

/// The compact card on Home: the three patterns the user's mistakes follow
/// most, with a bar each. Tapping it opens the full profile.
class WeakSpotsCard extends StatelessWidget {
  const WeakSpotsCard({super.key, required this.stats, required this.onTap});

  final ProfileStats stats;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = stats.top(3);
    final games = stats.games == 1 ? '1 game' : '${stats.games} games';
    return PressScale(
      child: LookCard(
        key: const Key('weak-spots-card'),
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Your weak spots',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Palette.textMuted),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'From $games you analyzed',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                const SizedBox(height: Space.md),
                if (top.isEmpty)
                  Text(
                    'No mistakes, blunders or misses so far. Nice.',
                    key: const Key('weak-spots-none'),
                    style: theme.textTheme.bodyMedium,
                  )
                else
                  for (var i = 0; i < top.length; i++) ...[
                    if (i > 0) const SizedBox(height: Space.md),
                    StatBarRow(
                      key: Key('weak-spot-${top[i].tag.name}'),
                      label: top[i].tag.label,
                      count: top[i].count,
                      fraction: top[i].share,
                      compact: true,
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
