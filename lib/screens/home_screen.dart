import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/mistake_tag.dart';
import '../learning/profile_stats.dart';
import '../models/chesscom_game.dart';
import '../models/chesscom_profile.dart';
import '../models/chesscom_stats.dart';
import '../models/parsed_game.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../puzzles/puzzle.dart';
import '../puzzles/puzzle_queue.dart';
import '../services/chesscom_client.dart';
import '../theme.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/app_logo.dart';
import '../widgets/game_row.dart';
import '../widgets/look_hero.dart';
import '../widgets/motion.dart';
import '../widgets/player_avatar.dart';
import '../widgets/practice_card.dart';
import '../widgets/time_control_icons.dart';
import '../widgets/skeleton.dart';
import '../widgets/weak_spots_card.dart';
import 'import_screen.dart';
import 'open_game.dart';
import 'play_setup_screen.dart';
import 'profile_screen.dart';
import 'time_class_summary_screen.dart';
import 'puzzles_screen.dart' show openPuzzleSolver, sessionSize;
import '../look.dart';
import '../widgets/look_card.dart';

/// Where a piece of Home data is in its life.
enum LoadStatus { idle, loading, ready, failed }

class Loaded<T> {
  const Loaded(this.status, [this.value, this.error]);

  static const idle = Loaded<Never>(LoadStatus.idle);

  final LoadStatus status;
  final T? value;
  final String? error;

  bool get isLoading => status == LoadStatus.loading;
}

/// Loads the chess.com data Home shows (ratings, recent games, profile) for
/// the connected user, and ignores answers that arrive after the user changed.
class HomeController extends ChangeNotifier {
  HomeController(this.client, {this.onRapid});

  final ChessComClient client;

  /// Told the player's rapid rating whenever the stats load (the library
  /// puzzles start there).
  final void Function(int rating)? onRapid;

  String? _user;
  int _token = 0;
  bool _disposed = false;

  Loaded<ChessComStats> stats = Loaded.idle;
  Loaded<List<ChessComGame>> games = Loaded.idle;
  Loaded<ChessComProfile> profile = Loaded.idle;

  /// Loads data for [username] (null clears it). Does nothing when that user
  /// is already loaded, unless [force]. [notify] is false when called while
  /// the tree is building, where the new state is read straight away.
  void load(String? username, {bool force = false, bool notify = true}) {
    final name = username?.trim().toLowerCase();
    final key = (name == null || name.isEmpty) ? null : name;
    if (!force && key == _user) return;
    _user = key;
    final token = ++_token;
    if (key == null) {
      stats = Loaded.idle;
      games = Loaded.idle;
      profile = Loaded.idle;
    } else {
      stats = const Loaded(LoadStatus.loading);
      games = const Loaded(LoadStatus.loading);
      profile = const Loaded(LoadStatus.loading);
      _fetch(token, () => client.fetchStats(key), (v) {
        stats = v;
        final rapid = v.value?.rapid;
        if (rapid != null) onRapid?.call(rapid);
      });
      _fetch(token, () => client.fetchRecentGames(key), (v) => games = v);
      _fetch(token, () => client.fetchProfile(key), (v) => profile = v);
    }
    if (notify) notifyListeners();
  }

  void reload() => load(_user, force: true);

  Future<void> _fetch<T>(
    int token,
    Future<T> Function() call,
    void Function(Loaded<T>) store,
  ) async {
    Loaded<T> result;
    try {
      result = Loaded(LoadStatus.ready, await call());
    } on ChessComException catch (e) {
      result = Loaded(LoadStatus.failed, null, e.message);
    }
    if (_disposed || token != _token) return;
    store(result);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The first tab: a welcome, the last game to continue, the user's ratings and
/// recent games, and the big "Analyze a game" button.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onOpenTab});

  /// Switches the shell to another tab (0 Home, 1 Games, 2 Puzzles, 3 More).
  final ValueChanged<int> onOpenTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    final controller = _controller ??= HomeController(
      session.client,
      onRapid: session.rememberRapid,
    );
    if (session.loaded) controller.load(session.username, notify: false);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _analyze() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const ImportScreen()));

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final controller = _controller!;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          _Header(
            username: session.username,
            profile: controller,
            onAvatarTap: () => widget.onOpenTab(3),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                controller.reload();
                // Look for new games too, silently: the pull does not wait
                // for the analysis.
                CatchUpScope.maybeOf(context)?.start(force: true);
              },
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  controller,
                  session.profile,
                  session.puzzles,
                ]),
                builder: (context, _) => _content(context, session, controller),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, AppSession session, HomeController c) {
    final user = session.username;
    var i = 0;
    // Only once at least one game has been analysed.
    final profile = session.profile.games.isEmpty
        ? null
        : ProfileStats.compute(session.profile.games);
    Widget? weakSpots() => profile == null
        ? null
        : FadeSlideIn(
            index: i++,
            child: WeakSpotsCard(
              stats: profile,
              onTap: () => openProfile(context),
            ),
          );
    // Practice from the user's own mistakes, when some is ready.
    final waiting = ownPuzzles(session.profile.games);
    final queue = waiting.isEmpty
        ? <Puzzle>[]
        : nextDue(
            waiting,
            session.puzzles.all,
            limit: sessionSize,
            weakTags: profile == null
                ? []
                : [
                    for (final t in profile.tags)
                      if (t.tag != MistakeTag.other) t.tag,
                  ],
          );
    final practice = queue.isEmpty
        ? null
        : PracticeCard(
            puzzle: queue.first,
            ready: countQueue(waiting, session.puzzles.all).total,
            onTap: () => openPuzzleSolver(context, queue),
          );
    // Not before the saved account is read: the card would flash by.
    final connect = session.loaded && user == null
        ? _ConnectCard(session: session)
        : null;
    final children = <Widget>[
      FadeSlideIn(
        index: i++,
        child: LookHero(
          first: connect ?? practice,
          onAnalyze: _analyze,
          onPlay: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const PlaySetupScreen()),
          ),
          onPuzzles: () => widget.onOpenTab(2),
        ),
      ),
      if (session.lastGame != null)
        FadeSlideIn(
          index: i++,
          child: _ContinueCard(
            game: session.lastGame!,
            onTap: () => _continue(session),
          ),
        ),
      if (user == null) ...[
        if (practice != null) FadeSlideIn(index: i++, child: practice),
        ?weakSpots(),
      ] else ...[
        FadeSlideIn(
          index: i++,
          child: _Ratings(stats: c.stats),
        ),
        ?weakSpots(),
        FadeSlideIn(
          index: i++,
          child: _RecentGames(
            games: c.games,
            username: user,
            onViewAll: () => widget.onOpenTab(1),
            onRetry: c.reload,
            onOpen: (g) => _openChessComGame(session, g, user),
          ),
        ),
      ],
    ];
    return ListView.separated(
      physics: AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
      itemCount: children.length,
      separatorBuilder: (_, _) => SizedBox(height: Space.xl),
      itemBuilder: (_, index) => children[index],
    );
  }

  void _openChessComGame(AppSession session, ChessComGame g, String user) {
    try {
      final parsed = ParsedGame.fromPgn(g.pgn);
      openGameViewer(
        context,
        fromChessCom: true,
        game: parsed,
        pgn: g.pgn,
        profileLoader: session.client.fetchProfile,
        orientation: g.isWhite(user) ? Side.white : Side.black,
      );
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open this game: ${e.message}')),
      );
    }
  }

  void _continue(AppSession session) {
    final saved = session.lastGame!;
    try {
      openGameViewer(
        context,
        fromChessCom: saved.online,
        game: ParsedGame.fromPgn(saved.pgn),
        pgn: saved.pgn,
        orientation: saved.orientation,
        profileLoader: saved.online ? session.client.fetchProfile : null,
      );
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open this game: ${e.message}')),
      );
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.username,
    required this.profile,
    required this.onAvatarTap,
  });

  final String? username;
  final HomeController profile;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('home-header'),
    padding: EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.sm),
    child: Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AppLogo(size: 36),
          ),
        ),
        ListenableBuilder(
          listenable: profile,
          builder: (context, _) => _AvatarChip(
            username: username,
            avatarUrl: profile.profile.value?.avatarUrl,
            onTap: onAvatarTap,
          ),
        ),
      ],
    ),
  );
}

class _AvatarChip extends StatelessWidget {
  const _AvatarChip({
    required this.username,
    required this.avatarUrl,
    required this.onTap,
  });

  final String? username;
  final String? avatarUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const fallback = PlayerAvatarPlaceholder(width: 36, height: 36);
    return Semantics(
      button: true,
      label: 'Account',
      child: InkResponse(
        key: const Key('home-avatar'),
        onTap: onTap,
        radius: 28,
        child: Padding(
          padding: const EdgeInsets.all(Space.sm),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: avatarUrl == null
                ? fallback
                : Image.network(
                    avatarUrl!,
                    width: 36,
                    height: 36,
                    cacheHeight: pictureHeight(context, 36),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.game, required this.onTap});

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

class _ConnectCard extends StatefulWidget {
  const _ConnectCard({required this.session});

  final AppSession session;

  @override
  State<_ConnectCard> createState() => _ConnectCardState();
}

class _ConnectCardState extends State<_ConnectCard> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.session.connect(name);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('connect-card'),
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Connect chess.com', style: theme.textTheme.titleSmall),
          SizedBox(height: Space.xs),
          Text(
            "We'll turn your mistakes into practice.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: Key('home-username'),
                  controller: _controller,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _connect(),
                  decoration: InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                    hintText: 'chess.com username',
                    errorText: _error,
                    errorMaxLines: 2,
                  ),
                ),
              ),
              SizedBox(width: Space.sm),
              FilledButton.tonal(
                key: Key('home-connect'),
                onPressed: _busy ? null : _connect,
                child: Text(_busy ? '...' : 'Connect'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: Space.md),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontSize: Type.title, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class _Ratings extends StatelessWidget {
  const _Ratings({required this.stats});

  final Loaded<ChessComStats> stats;

  @override
  Widget build(BuildContext context) {
    final s = stats.value;
    Widget tile(
      String keyName,
      TimeControlKind kind,
      String label,
      int? rating,
    ) {
      return Expanded(
        child: _RatingTile(
          key: Key('rating-$keyName'),
          kind: kind,
          label: label,
          rating: rating,
          loading: stats.isLoading,
          onTap: () => openTimeClassSummary(context, kind, stats: s),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Your ratings'),
        Row(
          children: [
            tile('rapid', TimeControlKind.rapid, 'Rapid', s?.rapid),
            SizedBox(width: Space.sm),
            tile('blitz', TimeControlKind.blitz, 'Blitz', s?.blitz),
            SizedBox(width: Space.sm),
            tile('bullet', TimeControlKind.bullet, 'Bullet', s?.bullet),
          ],
        ),
      ],
    );
  }
}

class _RatingTile extends StatelessWidget {
  const _RatingTile({
    super.key,
    required this.kind,
    required this.label,
    required this.rating,
    required this.loading,
    required this.onTap,
  });

  final TimeControlKind kind;
  final String label;
  final int? rating;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressScale(
      child: LookCard(
        color: look.tiles[kind.index % 3],
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('tile-${kind.name}'),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: Space.lg),
            child: _tileBody(theme),
          ),
        ),
      ),
    );
  }

  Widget _tileBody(ThemeData theme) {
    return Column(
      children: [
        TimeControlIcon(kind, size: 42),
        SizedBox(height: Space.sm),
        SizedBox(
          height: 26,
          child: Center(
            child: loading
                ? const Skeleton(width: 44, height: 18)
                : Text(
                    rating?.toString() ?? '-',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularFigures,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: Palette.textMuted,
            ),
          ],
        ),
      ],
    );
  }
}

class _RecentGames extends StatelessWidget {
  const _RecentGames({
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
        _SectionTitle(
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
