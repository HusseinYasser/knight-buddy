import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/mistake_tag.dart';
import '../learning/profile_stats.dart';
import '../models/chesscom_game.dart';
import '../models/parsed_game.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../puzzles/puzzle.dart';
import '../puzzles/puzzle_queue.dart';
import '../theme.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/look_hero.dart';
import '../widgets/motion.dart';
import '../widgets/practice_card.dart';
import '../widgets/weak_spots_card.dart';
import 'import_screen.dart';
import 'open_game.dart';
import 'play_setup_screen.dart';
import 'profile_screen.dart';
import 'puzzles/open_puzzle_solver.dart';
import 'home/home_controller.dart';
import 'home/home_header.dart';
import 'home/continue_card.dart';
import 'home/connect_card.dart';
import 'home/ratings.dart';
import 'home/recent_games.dart';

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

  /// The user's own games when an account is connected, else a game to paste.
  void _analyze(AppSession session) => session.username != null
      ? widget.onOpenTab(1)
      : Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const ImportScreen()));

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final controller = _controller!;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          HomeHeader(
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
        ? ConnectCard(session: session)
        : null;
    final children = <Widget>[
      FadeSlideIn(
        index: i++,
        child: LookHero(
          first: connect ?? practice,
          onAnalyze: () => _analyze(session),
          onPlay: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const PlaySetupScreen()),
          ),
          onPuzzles: () => widget.onOpenTab(2),
        ),
      ),
      if (session.lastGame != null)
        FadeSlideIn(
          index: i++,
          child: ContinueCard(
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
          child: Ratings(stats: c.stats),
        ),
        ?weakSpots(),
        FadeSlideIn(
          index: i++,
          child: RecentGames(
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
        initialIndex: saved.index,
        profileLoader: saved.online ? session.client.fetchProfile : null,
      );
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot open this game: ${e.message}')),
      );
    }
  }
}
