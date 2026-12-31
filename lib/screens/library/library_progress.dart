import '../../data/app_session.dart';
import '../../puzzles/library_level.dart';
import '../../puzzles/puzzle_library.dart';
import '../../puzzles/puzzle_theme.dart';
import 'start_library_session.dart';

/// How many puzzles the next round of [themes] would have (0 to a full
/// round), for the label on a Start button.
int roundPreview(
  AppSession session,
  Set<String> themes,
  Difficulty? band,
  DateTime now,
) {
  final initial = session.rapidRating ?? LibraryLevel.defaultStart;
  final target = band?.target ?? session.puzzles.levelFor(initial).target;
  return pickLibrary(
    session.library.puzzles,
    session.puzzles.all,
    themes: themes,
    target: target,
    band: band,
    now: now,
    limit: librarySessionSize,
  ).length;
}

/// "313 puzzles" or "313 puzzles · 24 solved": always a count of puzzles.
String countLine(({int total, int solved}) c) => c.solved == 0
    ? '${c.total} puzzles'
    : '${c.total} puzzles · ${c.solved} solved';

/// How many puzzles of [themes] exist (inside [band]) and are solved.
({int total, int solved}) progressOn(
  AppSession session,
  Iterable<String> themes, {
  Difficulty? band,
}) => themeCount(
  session.library.puzzles,
  session.puzzles.all,
  themes,
  band: band,
);

/// What a Start button says: the round it starts, "Continue" when the theme
/// is under way, or "Practise" when everything new is done.
String startLabel(({int total, int solved}) progress, int roundSize) {
  if (roundSize == 0) return 'Practice';
  return progress.solved > 0 ? 'Continue' : 'Start $roundSize';
}
