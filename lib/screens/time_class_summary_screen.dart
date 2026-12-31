import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/game_profile.dart';
import '../learning/summary_stats.dart';
import '../models/chesscom_stats.dart';
import '../models/parsed_game.dart';
import '../services/chesscom_client.dart';
import '../theme.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/time_control_icons.dart';
import 'open_game.dart';
import 'time_class/summary_header.dart';
import 'time_class/results_card.dart';
import 'time_class/quality_card.dart';
import 'time_class/accuracy_card.dart';
import 'time_class/summary_states.dart';

/// Opens the summary of [kind] (rapid, blitz or bullet).
Future<void> openTimeClassSummary(
  BuildContext context,
  TimeControlKind kind, {
  ChessComStats? stats,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => TimeClassSummaryScreen(initial: kind, stats: stats),
  ),
);

/// How the user plays one time class: results, the quality of their moves and
/// their accuracy over time.
///
/// The numbers have two bases and the screen says which is which:
/// * results come from every game of the class the app has seen;
/// * move quality and accuracy come only from the games the engine analysed.
class TimeClassSummaryScreen extends StatefulWidget {
  const TimeClassSummaryScreen({
    super.key,
    this.initial = TimeControlKind.rapid,
    this.stats,
  });

  final TimeControlKind initial;

  /// The current ratings, when Home has them.
  final ChessComStats? stats;

  @override
  State<TimeClassSummaryScreen> createState() => _TimeClassSummaryState();
}

class _TimeClassSummaryState extends State<TimeClassSummaryScreen> {
  late TimeControlKind _kind = widget.initial;
  SummaryPeriod _period = SummaryPeriod.last20;
  int? _selected;
  bool _opening = false;

  void _setKind(TimeControlKind kind) => setState(() {
    _kind = kind;
    _selected = null;
  });

  void _setPeriod(SummaryPeriod period) => setState(() {
    _period = period;
    _selected = null;
  });

  int? _rating(TimeClassSummary summary) {
    final s = widget.stats;
    final live = switch (_kind) {
      TimeControlKind.rapid => s?.rapid,
      TimeControlKind.blitz => s?.blitz,
      TimeControlKind.bullet => s?.bullet,
    };
    return live ?? summary.ratingNow;
  }

  /// Looks for new games, silently: the pull does not wait for the analysis.
  Future<void> _refresh() async {
    unawaited(CatchUpScope.maybeOf(context)?.start(force: true));
  }

  /// Opens the analysed game in the viewer: from the saved PGN when there is
  /// one, else from chess.com's recent games.
  Future<void> _openGame(AppSession session, GameProfile game) async {
    if (_opening) return;
    _opening = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      var pgn = game.pgn;
      final user = session.username;
      if (pgn == null && user != null) {
        final recent = await session.client.fetchRecentGames(user);
        for (final g in recent) {
          if (g.url == game.id) pgn = g.pgn;
        }
      }
      if (!mounted) return;
      if (pgn == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't load this game.")),
        );
        return;
      }
      final parsed = ParsedGame.fromPgn(pgn);
      await openGameViewer(
        context,
        fromChessCom: true,
        game: parsed,
        pgn: pgn,
        orientation: game.color,
        profileLoader: session.client.fetchProfile,
      );
    } on ChessComException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FormatException {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open this game.")),
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final store = session.profile;
    return Scaffold(
      key: const Key('summary-screen'),
      appBar: AppBar(title: const Text('Your games')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: store,
                builder: (context, _) {
                  if (session.username == null) return const NoAccount();
                  if (!store.loaded) return const SummarySkeleton();
                  final summary = summarize(
                    index: store.index,
                    analysed: store.games,
                    timeClass: _kind.name,
                    period: _period,
                  );
                  final picked = _selected;
                  final point =
                      picked != null && picked < summary.accuracy.points.length
                      ? summary.accuracy.points[picked]
                      : null;
                  final children = <Widget>[
                    KindSwitcher(kind: _kind, onChanged: _setKind),
                    SummaryHeader(
                      kind: _kind,
                      rating: _rating(summary),
                      period: _period,
                      onPeriod: _setPeriod,
                    ),
                    if (!summary.hasResults)
                      EmptyClass(kind: _kind)
                    else ...[
                      ResultsCard(summary: summary),
                      QualityCard(summary: summary),
                      AccuracyCard(
                        summary: summary,
                        selected: _selected,
                        onSelect: (i) => setState(() => _selected = i),
                        onOpen: point == null
                            ? null
                            : () {
                                final g = store.games.firstWhere(
                                  (g) => g.id == point.gameId,
                                );
                                _openGame(session, g);
                              },
                      ),
                    ],
                  ];
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.separated(
                      key: const Key('summary-list'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.sm,
                        Space.lg,
                        Space.xl,
                      ),
                      itemCount: children.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: Space.md),
                      itemBuilder: (_, i) => children[i],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
