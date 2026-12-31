import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../puzzles/library_level.dart';
import '../../puzzles/puzzle.dart';
import '../../puzzles/puzzle_library.dart';
import '../../puzzles/puzzle_rounds.dart';
import '../../puzzles/puzzle_theme.dart';
import '../puzzle_solver_screen.dart';

/// How many puzzles one library session has.
const librarySessionSize = 10;

/// Starts a library session on [themes] (any when empty).
///
/// With no [band] the puzzles follow the player's level: they start at the
/// player's rating and get harder or easier as the puzzles go (see
/// [LibraryLevel]), the next one being chosen after each. With a [band] the
/// puzzles stay inside it.
Future<void> startLibrarySession(
  BuildContext context, {
  required Set<String> themes,
  required String title,
  Difficulty? band,
  DateTime? now,
}) {
  final session = SessionScope.of(context);
  final library = session.library;
  final store = session.puzzles;
  final initial = session.rapidRating ?? LibraryLevel.defaultStart;
  final at = now ?? DateTime.now();

  int target() => band?.target ?? store.levelFor(initial).target;
  List<Puzzle> pick(int limit, Set<String> skip) => pickLibrary(
    library.puzzles,
    store.all,
    themes: themes,
    target: target(),
    band: band,
    now: at,
    limit: limit,
    skip: skip,
  );

  var list = pick(librarySessionSize, const {});
  if (list.isEmpty) {
    list = practiceLibraryAgain(
      library.puzzles,
      store.all,
      themes: themes,
      band: band,
      limit: librarySessionSize,
    );
  }
  if (list.isEmpty) return Future.value();
  // Only "For me" follows the player's level puzzle by puzzle; every mode goes
  // on round after round until the theme (or the band) is used up.
  final follows = band == null;
  final rounds = PuzzleRounds(
    size: librarySessionSize,
    next: (seen, limit) => pick(limit, seen),
    again: (seen, limit) => practiceLibraryAgain(
      library.puzzles,
      store.all,
      themes: themes,
      band: band,
      limit: limit,
      skip: seen,
    ),
    progress: () => themeCount(library.puzzles, store.all, themes, band: band),
    exhaustedText: band == null
        ? "You've done every $title puzzle for now."
        : "You've done every $title puzzle at this level.",
  );
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PuzzleSolverScreen(
        puzzles: list,
        title: title,
        rounds: rounds,
        pickNext: follows ? (used) => pick(1, used).firstOrNull : null,
        onResult: follows
            ? (clean) => unawaited(
                store.applyLevelResult(clean: clean, initial: initial),
              )
            : null,
      ),
    ),
  );
}
