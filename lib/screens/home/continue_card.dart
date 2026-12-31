import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../theme.dart';
import '../../widgets/game_row.dart';
import '../../widgets/motion.dart';
import '../../widgets/look_card.dart';

class ContinueCard extends StatelessWidget {
  const ContinueCard({super.key, required this.game, required this.onTap});

  final SavedGame game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressScale(
      child: LookCard(
        key: const Key('continue-card'),
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Palette.win.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Palette.win,
                    size: 30,
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Continue',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Palette.win,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${game.white} vs ${game.black}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        'Opened ${shortDate(game.savedAt)}'
                        '${game.result == '*' ? '' : '  •  ${game.result}'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Palette.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Palette.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
