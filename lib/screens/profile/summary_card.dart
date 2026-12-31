import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/profile_stats.dart';
import '../../theme.dart';
import '../../widgets/coach_avatar.dart';

class SummaryCard extends StatelessWidget {
  const SummaryCard({super.key, required this.stats});

  final ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final games = stats.games == 1 ? '1 game' : '${stats.games} games';
    return SectionCard(
      key: const Key('profile-summary'),
      child: Row(
        children: [
          const CoachAvatar(size: 64),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$games analyzed',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stats.seriousMoves == 0
                      ? 'No mistakes, blunders or misses in '
                            '${stats.userMoves} of your moves.'
                      : '${stats.seriousMoves == 1 ? '1 mistake, blunder or miss' : '${stats.seriousMoves} mistakes, blunders and misses'} '
                            'in ${stats.userMoves} of your moves.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
