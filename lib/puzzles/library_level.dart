/// How hard the library puzzles are for the user right now, and how it moves.
///
/// The rule is deliberately plain, so it can be explained in one breath:
///
/// * it starts [lichessOffset] above the user's chess.com rapid rating (or
///   [defaultStart]'s): puzzles carry Lichess ratings, which run higher;
/// * three clean solves in a row (no wrong move, no hint, no solution shown)
///   make the puzzles 100 points harder;
/// * two puzzles in a row that were not solved cleanly make them 50 points
///   easier;
/// * it never leaves [min] to [max], the range of the bundled pack.
class LibraryLevel {
  const LibraryLevel({required this.target, this.good = 0, this.bad = 0});

  static const min = 500;
  static const max = 2300;
  static const stepUp = 100;
  static const stepDown = 50;
  static const upAfter = 3;
  static const downAfter = 2;

  /// Where a new player starts when their rating is not known.
  static const defaultStart = 700;

  /// Lichess ratings run roughly 200 to 400 points above chess.com ones, most
  /// at the lower end. An estimate: the level corrects itself from here.
  static const lichessOffset = 300;

  /// The level for a user with chess.com rapid rating [rating] (or null).
  factory LibraryLevel.start(int? rating) => LibraryLevel(
    target: ((rating ?? defaultStart) + lichessOffset).clamp(min, max),
  );

  /// The rating the next puzzles aim for.
  final int target;

  /// Clean solves in a row, and not-clean ones in a row (one of them is 0).
  final int good;
  final int bad;

  /// The level after one more puzzle.
  LibraryLevel after({required bool clean}) {
    if (clean) {
      final streak = good + 1;
      if (streak >= upAfter) {
        return LibraryLevel(target: (target + stepUp).clamp(min, max));
      }
      return LibraryLevel(target: target, good: streak);
    }
    final streak = bad + 1;
    if (streak >= downAfter) {
      return LibraryLevel(target: (target - stepDown).clamp(min, max));
    }
    return LibraryLevel(target: target, bad: streak);
  }

  Map<String, Object?> toJson() => {'v': 2, 't': target, 'g': good, 'b': bad};

  static LibraryLevel? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return LibraryLevel(
        // Levels saved before version 2 were on the chess.com scale.
        target: ((json['t'] as int) + (json['v'] == null ? lichessOffset : 0))
            .clamp(min, max),
        good: json['g'] as int,
        bad: json['b'] as int,
      );
    } on Object {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is LibraryLevel &&
      other.target == target &&
      other.good == good &&
      other.bad == bad;

  @override
  int get hashCode => Object.hash(target, good, bad);
}
