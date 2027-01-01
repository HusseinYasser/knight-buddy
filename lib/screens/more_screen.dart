import 'package:material_ui/material_ui.dart';

import '../widgets/section_card.dart';
import '../app_licenses.dart';
import '../data/app_session.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/review_navigator.dart';
import 'more/profile_tile.dart';
import 'more/storage_section.dart';

export 'more/storage_section.dart' show formatBytes;
import 'more/username_dialog.dart';

/// Settings and about: the chess.com account, the piece set, and a short note
/// about the app.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final theme = Theme.of(context);
    final user = session.username;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.lg,
          Space.lg,
          Space.xl,
        ),
        children: [
          Text(
            'More',
            style: theme.textTheme.titleMedium?.copyWith(fontSize: 22),
          ),
          const SizedBox(height: Space.lg),
          FadeSlideIn(
            child: SectionCard(
              title: 'Chess.com account',
              child: user == null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connect your account to see your ratings and '
                          'recent games on Home.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Palette.textMuted,
                          ),
                        ),
                        const SizedBox(height: Space.md),
                        FilledButton.tonal(
                          key: const Key('more-connect'),
                          onPressed: () => askForUsername(context, session),
                          child: const Text('Connect chess.com'),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: Palette.win,
                              size: 20,
                            ),
                            const SizedBox(width: Space.sm),
                            Expanded(
                              child: Text(
                                'Connected as $user',
                                key: const Key('more-user'),
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        Wrap(
                          spacing: Space.sm,
                          children: [
                            FilledButton.tonal(
                              key: const Key('more-change-user'),
                              onPressed: () => askForUsername(context, session),
                              child: const Text('Change'),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Brand.greenBright,
                              ),
                              key: const Key('more-disconnect'),
                              onPressed: () => session.setUsername(null),
                              child: const Text('Disconnect'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: Space.md),
          FadeSlideIn(index: 1, child: ProfileTile(session: session)),
          const SizedBox(height: Space.md),
          const FadeSlideIn(
            index: 2,
            child: SectionCard(title: 'Pieces', child: PieceSetPicker()),
          ),
          const SizedBox(height: Space.md),
          const FadeSlideIn(index: 3, child: StorageSection()),
          const SizedBox(height: Space.md),
          FadeSlideIn(
            index: 4,
            child: SectionCard(
              title: 'About',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Knight Buddy 1.0.1', style: theme.textTheme.titleSmall),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Created by Hussein Yasser',
                    key: const Key('about-author'),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'Games are analyzed on your phone by Stockfish. '
                    'The app only goes online to get games, ratings and '
                    'pictures from chess.com.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'Puzzles come from the Lichess puzzle database, which is '
                    'released under the CC0 license.',
                    key: const Key('about-puzzles'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    '$appLicenseNotice Source code: $sourceCodeUrl',
                    key: const Key('about-licence'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                  InkWell(
                    key: const Key('more-licenses'),
                    onTap: () => openLicenses(context),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Licenses',
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Palette.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
