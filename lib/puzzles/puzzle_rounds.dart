import 'puzzle.dart';

/// How a library session goes on after its first round of puzzles: the solver
/// asks for the next round when one is finished, and says so when there is
/// nothing left.
class PuzzleRounds {
  const PuzzleRounds({
    required this.next,
    required this.again,
    required this.progress,
    required this.exhaustedText,
    this.size = 10,
  });

  /// The puzzles of the next round: new ones (or due again) that are not in
  /// [seen], at most the asked number. Empty when the theme is used up.
  final List<Puzzle> Function(Set<String> seen, int limit) next;

  /// Puzzles to practise once everything is done, not in [seen].
  final List<Puzzle> Function(Set<String> seen, int limit) again;

  /// The theme's puzzle count and how many are solved, read when shown.
  final ({int total, int solved}) Function() progress;

  /// What the round summary says when [next] has nothing.
  final String exhaustedText;

  /// How many puzzles a round has.
  final int size;
}
