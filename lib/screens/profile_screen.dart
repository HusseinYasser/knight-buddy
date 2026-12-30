import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/game_profile.dart';
import '../learning/profile_catch_up.dart';
import '../learning/profile_stats.dart';
import '../theme.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import '../widgets/stat_bar_row.dart';
import '../look.dart';

/// Opens the profile screen.
Future<void> openProfile(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()));

/// What the user keeps getting wrong, counted from their own analysed games:
/// the patterns behind their mistakes, the phase of the game, and the trend.
/// Everything here is plain counting; nothing is sent anywhere.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// Starts (or restarts) the catch-up over the recent chess.com games. It is
  /// the same background job the app runs when it opens, so there is only
  /// ever one; it keeps going if the screen is left.
  void _analyze() => CatchUpScope.maybeOf(context)?.start(asked: true);

  Future<void> _reset(AppSession session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset this profile?'),
        content: Text(
          'This forgets every mistake counted for '
          '${session.username ?? 'this profile'}. Your games, your puzzle '
          'progress and your chess.com account are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('profile-reset-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // A background run would add the games it is on to the empty profile.
    CatchUpScope.maybeOf(context)?.profileReset();
    await session.profile.clear();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final store = session.profile;
    return Scaffold(
      key: const Key('profile-screen'),
      appBar: AppBar(title: const Text('Your profile')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (!store.loaded) return const _ProfileSkeleton();
            final stats = ProfileStats.compute(store.games);
            final children = <Widget>[
              _OwnerCard(username: session.username),
              if (stats.isEmpty)
                const _EmptyCard()
              else ...[
                _SummaryCard(stats: stats),
                _WeakSpotsCard(stats: stats),
                if (stats.seriousMoves > 0) _PhaseCard(stats: stats),
                _TrendCard(stats: stats, all: store.games),
              ],
              _AnalyzeCard(
                session: session,
                catchUp: CatchUpScope.maybeOf(context),
                onAnalyze: _analyze,
              ),
              if (!stats.isEmpty)
                Align(
                  child: TextButton(
                    key: const Key('profile-reset'),
                    style: TextButton.styleFrom(
                      foregroundColor: Palette.textMuted,
                    ),
                    onPressed: () => _reset(session),
                    child: const Text('Reset profile'),
                  ),
                ),
            ];
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.xl,
              ),
              itemCount: children.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => FadeSlideIn(index: i, child: children[i]),
            );
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, this.title, required this.child});

  final String? title;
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
          if (title != null) ...[
            Text(
              title!.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: Palette.textMuted,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          child,
        ],
      ),
    );
  }
}

/// Whose profile this is: the connected chess.com account (each account has
/// its own), or a note that none is connected.
class _OwnerCard extends StatelessWidget {
  const _OwnerCard({required this.username});

  final String? username;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = username;
    return _Card(
      key: const Key('profile-owner'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            user == null ? 'No account connected' : 'Profile: $user',
            key: const Key('profile-owner-name'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            user == null
                ? 'Connect your chess.com account in More to build a '
                      'profile from your own games.'
                : 'Counted from your own games only.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Card(
      key: const Key('profile-empty'),
      child: Column(
        children: [
          const CoachAvatar(size: 96),
          const SizedBox(height: Space.md),
          Text(
            'Nothing here yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Open a game and let it finish analyzing, or analyze your recent '
            'games below. I will start to spot what you keep missing.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stats});

  final ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final games = stats.games == 1 ? '1 game' : '${stats.games} games';
    return _Card(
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

class _WeakSpotsCard extends StatelessWidget {
  const _WeakSpotsCard({required this.stats});

  final ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final top = stats.top(5);
    return _Card(
      key: const Key('profile-weak-spots'),
      title: 'Top weak spots',
      child: top.isEmpty
          ? Text(
              'Nothing yet. Every mistake, blunder or miss you make is '
              'counted here.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Palette.textMuted),
            )
          : Column(
              children: [
                for (var i = 0; i < top.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.lg),
                  StatBarRow(
                    key: Key('profile-tag-${top[i].tag.name}'),
                    label: top[i].tag.label,
                    detail: top[i].tag.explanation,
                    count: top[i].count,
                    fraction: top[i].share,
                  ),
                ],
              ],
            ),
    );
  }
}

class _PhaseCard extends StatelessWidget {
  const _PhaseCard({required this.stats});

  final ProfileStats stats;

  @override
  Widget build(BuildContext context) => _Card(
    key: const Key('profile-phases'),
    title: 'By phase of the game',
    child: Column(
      children: [
        for (var i = 0; i < stats.phases.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.lg),
          StatBarRow(
            key: Key('profile-phase-${stats.phases[i].phase.name}'),
            label: stats.phases[i].phase.label,
            detail: stats.phases[i].phase.hint,
            count: stats.phases[i].count,
            fraction: stats.phases[i].share,
          ),
        ],
      ],
    ),
  );
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.stats, required this.all});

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

    return _Card(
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

class _AnalyzeCard extends StatelessWidget {
  const _AnalyzeCard({
    required this.session,
    required this.catchUp,
    required this.onAnalyze,
  });

  final AppSession session;
  final ProfileCatchUp? catchUp;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: Palette.textMuted,
    );
    final b = catchUp;
    return _Card(
      key: const Key('profile-analyze-card'),
      title: 'Build it from your games',
      child: b == null
          ? _idle(context, muted)
          : ListenableBuilder(
              listenable: b,
              builder: (context, _) => _forRun(context, b, muted),
            ),
    );
  }

  Widget _button({required String label}) => FilledButton.icon(
    key: const Key('profile-analyze'),
    onPressed: onAnalyze,
    style: FilledButton.styleFrom(
      backgroundColor: Brand.green,
      foregroundColor: Brand.onGreen,
    ),
    icon: const Icon(Icons.insights_rounded),
    label: Text(label),
  );

  Widget _idle(BuildContext context, TextStyle? muted) {
    if (session.username == null) {
      return Text(
        'Connect your chess.com account in More, and I can analyze your '
        'recent games here.',
        key: const Key('profile-needs-account'),
        style: muted,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'I will look at your latest games from chess.com on this phone and '
          'add your mistakes to the profile. It takes a few seconds a game.',
          style: muted,
        ),
        const SizedBox(height: Space.md),
        _button(label: 'Analyze more games'),
      ],
    );
  }

  static const _allIn =
      'All your recent games are in your profile. '
      'New ones are added by themselves.';

  /// Older records that were only brought up to date are not new games.
  static String _doneText(ProfileCatchUp b) {
    final added = b.total - b.reanalysing;
    if (added == 0) return _allIn;
    final text = added == 1 ? 'Added 1 game.' : 'Added $added games.';
    return b.moreGames == 0 ? '$text $_allIn' : text;
  }

  Widget _forRun(BuildContext context, ProfileCatchUp b, TextStyle? muted) {
    // Work the user did not ask for is not their concern.
    if (!b.isAsked) {
      final nothingLeft = b.status == CatchUpStatus.done && b.moreGames == 0;
      return nothingLeft && session.username != null
          ? Text(_allIn, key: const Key('profile-all-in'), style: muted)
          : _idle(context, muted);
    }
    switch (b.status) {
      case CatchUpStatus.idle:
        return _idle(context, muted);
      case CatchUpStatus.fetching:
      case CatchUpStatus.running:
        final fetching = b.status == CatchUpStatus.fetching;
        return Column(
          key: const Key('profile-progress'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fetching || b.total == 0 ? null : b.done / b.total,
                minHeight: 8,
                color: Brand.greenBright,
                backgroundColor: Surfaces.page,
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              fetching
                  ? 'Fetching your games from chess.com...'
                  : 'Looking through your games. You can keep using the app.',
              style: muted,
            ),
            const SizedBox(height: Space.sm),
            TextButton(
              key: const Key('profile-cancel'),
              style: TextButton.styleFrom(
                foregroundColor: Brand.greenBright,
                padding: EdgeInsets.zero,
                minimumSize: const Size(64, 44),
                alignment: Alignment.centerLeft,
              ),
              onPressed: b.cancel,
              child: const Text('Cancel'),
            ),
          ],
        );
      case CatchUpStatus.done:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: const Key('profile-done'),
              _doneText(b),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (b.moreGames > 0) ...[
              const SizedBox(height: Space.md),
              _button(label: 'Analyze more games'),
            ],
          ],
        );
      case CatchUpStatus.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: const Key('profile-error'),
              b.error ?? 'Something went wrong.',
              style: muted?.copyWith(color: Palette.loss),
            ),
            const SizedBox(height: Space.md),
            _button(label: 'Try again'),
          ],
        );
      case CatchUpStatus.cancelled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stopped. Games finished so far are kept.', style: muted),
            const SizedBox(height: Space.md),
            _button(label: 'Analyze more games'),
          ],
        );
    }
  }
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    key: const Key('profile-loading'),
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(Space.lg),
    children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(height: Space.md),
        Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: ShapeDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            shape: look.cardShape,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 120, height: 12),
              SizedBox(height: Space.md),
              Skeleton(height: 16),
              SizedBox(height: Space.sm),
              Skeleton(width: 220, height: 12),
              SizedBox(height: Space.md),
              Skeleton(height: 8),
            ],
          ),
        ),
      ],
    ],
  );
}
