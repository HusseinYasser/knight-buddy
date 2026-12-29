import 'package:material_ui/material_ui.dart';

import '../analysis/analysis_cache.dart';
import '../analysis/analysis_cache_scope.dart';
import '../app_licenses.dart';
import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/review_navigator.dart';
import 'profile_screen.dart';
import '../look.dart';
import '../widgets/look_card.dart';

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
            child: _Section(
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
                          onPressed: () => _askForUsername(context, session),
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
                              onPressed: () =>
                                  _askForUsername(context, session),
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
          FadeSlideIn(index: 1, child: _ProfileTile(session: session)),
          const SizedBox(height: Space.md),
          const FadeSlideIn(
            index: 2,
            child: _Section(title: 'Pieces', child: PieceSetPicker()),
          ),
          const SizedBox(height: Space.md),
          const FadeSlideIn(index: 3, child: _StorageSection()),
          const SizedBox(height: Space.md),
          FadeSlideIn(
            index: 4,
            child: _Section(
              title: 'About',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Knight Buddy 1.0.0', style: theme.textTheme.titleSmall),
                  const SizedBox(height: Space.xs),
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

/// The way into the profile: what the user's mistakes have in common.
class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.session});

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

/// Asks for a chess.com username and connects it. Shared by More and Home.
Future<void> _askForUsername(BuildContext context, AppSession session) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _UsernameDialog(),
  );
  if (name == null || name.isEmpty) return;
  final error = await session.connect(name);
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

/// How much room the analysis cache takes, and a way to empty it. Hidden when
/// the app has no cache.
class _StorageSection extends StatefulWidget {
  const _StorageSection();

  @override
  State<_StorageSection> createState() => _StorageSectionState();
}

class _StorageSectionState extends State<_StorageSection> {
  AnalysisCache? _cache;
  CacheStats? _stats;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cache = AnalysisCacheScope.maybeOf(context);
    if (cache == _cache) return;
    _cache = cache;
    _refresh();
  }

  Future<void> _refresh() async {
    final cache = _cache;
    if (cache == null) return;
    final stats = await cache.stats();
    if (mounted && cache == _cache) setState(() => _stats = stats);
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('more-cache-dialog'),
        title: const Text('Clear the analysis cache?'),
        content: const Text(
          'Games you open next will be analyzed again (a few seconds each). '
          'Your profile and puzzles are not affected.',
        ),
        actions: [
          TextButton(
            key: const Key('more-cache-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('more-cache-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _cache?.clear();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    // Nothing to show when the app keeps no cache.
    if (_cache == null || _cache is NoAnalysisCache) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final stats = _stats;
    return _Section(
      title: 'Storage',
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Analysis cache', style: theme.textTheme.titleSmall),
                const SizedBox(height: Space.xs),
                Text(
                  stats == null
                      ? 'Checking...'
                      : '${stats.games} ${stats.games == 1 ? 'game' : 'games'}'
                            ', ${formatBytes(stats.bytes)}',
                  key: const Key('more-cache-size'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  'Opening a game you analyzed before is instant.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          OutlinedButton(
            key: const Key('more-cache-clear'),
            onPressed: stats == null || stats.games == 0 ? null : _clear,
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

/// `0 B`, `812 KB`, `1.4 MB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('chess.com username'),
    content: TextField(
      key: const Key('username-dialog-input'),
      controller: _controller,
      autofocus: true,
      autocorrect: false,
      textInputAction: TextInputAction.done,
      onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      decoration: const InputDecoration(labelText: 'Username'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('username-dialog-save'),
        onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
        child: const Text('Connect'),
      ),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: Palette.textMuted,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.md),
          child,
        ],
      ),
    );
  }
}
