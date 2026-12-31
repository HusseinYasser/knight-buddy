import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../learning/mistake_tag.dart';
import '../../learning/profile_stats.dart';
import '../../puzzles/own_puzzle_builder.dart';
import '../../puzzles/puzzle.dart';
import '../../puzzles/puzzle_queue.dart';
import '../puzzle_solver_screen.dart';

/// Opens the trainer on [puzzles].
Future<void> openPuzzleSolver(
  BuildContext context,
  List<Puzzle> puzzles, {
  String title = 'Your mistakes',
}) {
  if (puzzles.isEmpty) return Future.value();
  final session = SessionScope.maybeOf(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PuzzleSolverScreen(
        puzzles: puzzles,
        title: title,
        more: session == null ? null : () => _more(session),
      ),
    ),
  );
}

/// The next session from the user's own games. Empty when nothing is waiting.
List<Puzzle> _more(AppSession session) {
  final games = session.profile.games;
  if (games.isEmpty) return const [];
  return nextDue(
    ownPuzzles(games),
    session.puzzles.all,
    weakTags: [
      for (final t in ProfileStats.compute(games).tags)
        if (t.tag != MistakeTag.other) t.tag,
    ],
    limit: sessionSize,
  );
}

/// How many puzzles a training session has.
const sessionSize = 10;
