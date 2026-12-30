import 'package:material_ui/material_ui.dart';

import '../../models/chesscom_game.dart';
import '../../theme.dart';
import '../../widgets/game_row.dart';
import '../../widgets/motion.dart';
import '../../look.dart';
import 'home_controller.dart';
import 'home_section_title.dart';

class RecentGames extends StatelessWidget {
  const RecentGames({
    super.key,
    required this.games,
    required this.username,
    required this.onViewAll,
    required this.onRetry,
    required this.onOpen,
  });

  final Loaded<List<ChessComGame>> games;
  final String username;
  final VoidCallback onViewAll;
  final VoidCallback onRetry;
  final ValueChanged<ChessComGame> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = games.value ?? const <ChessComGame>[];
    final Widget body;
    if (games.isLoading || games.status == LoadStatus.idle) {
      body = Column(
        key: const Key('games-loading'),
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            const GameRowSkeleton(),
          ],
        ],
      );
    } else if (games.status == LoadStatus.failed) {
      body = Container(
        key: const Key('games-error'),
        width: double.infinity,
        padding: const EdgeInsets.all(Space.lg),
        decoration: ShapeDecoration(
          color: theme.colorScheme.surfaceContainer,
          shape: look.cardShape,
        ),
        child: Column(
          children: [
            Text(
              games.error ?? 'Could not load games.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            const SizedBox(height: Space.sm),
            TextButton(
              key: const Key('home-retry'),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ),
      );
    } else if (list.isEmpty) {
      body = Container(
        key: const Key('games-empty'),
        width: double.infinity,
        padding: const EdgeInsets.all(Space.lg),
        decoration: ShapeDecoration(
          color: theme.colorScheme.surfaceContainer,
          shape: look.cardShape,
        ),
        child: Text(
          'No games in the last two months. Play one and it will show up here.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: Palette.textMuted),
        ),
      );
    } else {
      body = Column(
        children: [
          for (var i = 0; i < list.length && i < 5; i++) ...[
            if (i > 0) const SizedBox(height: Space.sm),
            FadeSlideIn(
              index: i,
              child: GameRow(
                key: Key('recent-${list[i].url}'),
                game: list[i],
                username: username,
                onTap: () => onOpen(list[i]),
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeSectionTitle(
          'Recent games',
          trailing: TextButton(
            key: const Key('view-all-games'),
            style: TextButton.styleFrom(foregroundColor: Brand.greenBright),
            onPressed: onViewAll,
            child: const Text('View all'),
          ),
        ),
        body,
      ],
    );
  }
}
