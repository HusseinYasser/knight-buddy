import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../learning/mistake_tag.dart';
import '../puzzles/puzzle_queue.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'puzzle_library_section.dart';
import 'puzzles/open_puzzle_solver.dart';
import 'puzzles/train_card.dart';
import 'puzzles/stats_row.dart';
import 'puzzles/puzzle_list.dart';
import 'puzzles/puzzles_states.dart';

/// The Puzzles tab: puzzles made from the user's own mistakes, what is due,
/// and how the training is going.
class PuzzlesScreen extends StatelessWidget {
  const PuzzlesScreen({super.key, this.now});

  /// The time "now" for what is due. Tests pass a fixed one.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([session.profile, session.puzzles]),
        builder: (context, _) {
          if (!session.profile.loaded || !session.puzzles.loaded) {
            return const PuzzlesLoading();
          }
          return _Content(session: session, now: now ?? DateTime.now());
        },
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.session, required this.now});

  final AppSession session;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final games = session.profile.games;
    final puzzles = ownPuzzles(games);
    final progress = session.puzzles;
    final counts = countQueue(puzzles, progress.all, now: now);
    final stats = games.isEmpty ? null : ProfileStats.compute(games);
    final weak = stats == null
        ? const <MistakeTag>[]
        : [
            for (final t in stats.tags)
              if (t.tag != MistakeTag.other) t.tag,
          ];

    void train() {
      final queue = nextDue(
        puzzles,
        progress.all,
        weakTags: weak,
        now: now,
        limit: sessionSize,
      );
      final list = queue.isEmpty
          ? practiceAgain(puzzles, progress.all, limit: sessionSize)
          : queue;
      openPuzzleSolver(context, list);
    }

    final children = <Widget>[
      Text('Puzzles', style: Theme.of(context).textTheme.headlineSmall),
      if (puzzles.isEmpty)
        EmptyPuzzlesCard(hasGames: games.isNotEmpty)
      else
        TrainCard(total: puzzles.length, counts: counts, onTrain: train),
      StatsRow(progress: progress, now: now),
      LibrarySections(stats: stats, now: now),
      if (puzzles.isNotEmpty)
        PuzzleList(puzzles: puzzles, progress: progress, now: now),
    ];
    return ListView.separated(
      key: const Key('puzzles-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.md,
        Space.lg,
        Space.xl,
      ),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(height: Space.lg),
      itemBuilder: (_, i) => FadeSlideIn(index: i, child: children[i]),
    );
  }
}
