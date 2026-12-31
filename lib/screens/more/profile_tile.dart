import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../learning/profile_stats.dart';
import '../../theme.dart';
import '../profile_screen.dart';
import '../../widgets/look_card.dart';

/// The way into the profile: what the user's mistakes have in common.
class ProfileTile extends StatelessWidget {
  const ProfileTile({super.key, required this.session});

  final AppSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: session.profile,
      builder: (context, _) {
        final games = ProfileStats.compute(session.profile.games).games;
        return LookCard(
          key: const Key('more-profile'),
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(Radii.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => openProfile(context),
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
                    child: Icon(Icons.insights_rounded, color: Palette.win),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your profile', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          games == 0
                              ? 'See what you keep getting wrong'
                              : games == 1
                              ? '1 game analyzed'
                              : '$games games analyzed',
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
        );
      },
    );
  }
}
