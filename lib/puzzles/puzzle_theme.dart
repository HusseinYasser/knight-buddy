import '../learning/mistake_tag.dart';
import '../learning/profile_stats.dart';

/// How hard a library puzzle is, by its Lichess rating.
enum Difficulty {
  easy('Easy', 500, 1099),
  medium('Medium', 1100, 1599),
  hard('Hard', 1600, 2400);

  const Difficulty(this.label, this.min, this.max);

  final String label;
  final int min;
  final int max;

  bool contains(int rating) => rating >= min && rating <= max;

  /// The middle of the band, where a session in this band aims.
  int get target => (min + max) ~/ 2;
}

/// What a group of library puzzles is about: the plain name the app shows, and
/// one line saying what to look for. No opening names anywhere.
///
/// [name] is the Lichess theme the puzzles carry, and must match the pack
/// (tool/build_puzzle_pack.py lists the same names).
class PuzzleTheme {
  const PuzzleTheme(this.name, this.label, this.blurb, this.group);

  final String name;
  final String label;
  final String blurb;
  final ThemeGroup group;
}

enum ThemeGroup {
  tactics('Tactics'),
  checkmates('Checkmates'),
  phases('Openings and endgames');

  const ThemeGroup(this.label);
  final String label;
}

class PuzzleThemes {
  const PuzzleThemes._();

  static const all = <PuzzleTheme>[
    PuzzleTheme(
      'hangingPiece',
      'Hanging pieces',
      'Spot a piece nobody is defending and win it.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'fork',
      'Forks',
      'One move attacks two pieces at once.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'pin',
      'Pins',
      'A piece cannot move without exposing a more valuable one behind it.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'skewer',
      'Skewers',
      'Attack a valuable piece so it has to move and drops the one behind it.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'discoveredAttack',
      'Discovered attacks',
      'Move one piece to unleash an attack from another.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'deflection',
      'Deflection',
      'Pull a defender away from the job it is doing.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'attraction',
      'Attraction',
      'Lure a piece onto a square where it can be hit.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'sacrifice',
      'Sacrifices',
      'Give up material to win something bigger.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'trappedPiece',
      'Trapped pieces',
      'A piece has nowhere safe to go.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'capturingDefender',
      'Remove the defender',
      'Take the piece that is guarding another one.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'exposedKing',
      'Exposed kings',
      'Attack a king that has lost its cover.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'quietMove',
      'Quiet moves',
      'A calm move that sets up a threat that cannot be stopped.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'defensiveMove',
      'Defence',
      'Find the only move that holds the position together.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'promotion',
      'Promotion',
      'Get a pawn all the way to the last rank.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'advantage',
      'Convert the advantage',
      'Turn a better position into a clear win.',
      ThemeGroup.tactics,
    ),
    PuzzleTheme(
      'mateIn1',
      'Mate in 1',
      'Find the move that ends the game.',
      ThemeGroup.checkmates,
    ),
    PuzzleTheme(
      'mateIn2',
      'Mate in 2',
      'Force checkmate in two moves.',
      ThemeGroup.checkmates,
    ),
    PuzzleTheme(
      'mateIn3',
      'Mate in 3',
      'Force checkmate in three moves.',
      ThemeGroup.checkmates,
    ),
    PuzzleTheme(
      'backRankMate',
      'Back-rank mates',
      'The king is boxed in by its own pawns.',
      ThemeGroup.checkmates,
    ),
    PuzzleTheme(
      'smotheredMate',
      'Smothered mates',
      'A knight checkmates a king smothered by its own pieces.',
      ThemeGroup.checkmates,
    ),
    PuzzleTheme(
      'opening',
      'Early tactics',
      'Tactics in the first moves of a game.',
      ThemeGroup.phases,
    ),
    PuzzleTheme(
      'endgame',
      'Endgames',
      'Positions with few pieces left.',
      ThemeGroup.phases,
    ),
    PuzzleTheme(
      'pawnEndgame',
      'Pawn endgames',
      'Only kings and pawns are left.',
      ThemeGroup.phases,
    ),
    PuzzleTheme(
      'rookEndgame',
      'Rook endgames',
      'Rooks and pawns are left.',
      ThemeGroup.phases,
    ),
  ];

  static PuzzleTheme? byName(String name) {
    for (final t in all) {
      if (t.name == name) return t;
    }
    return null;
  }

  static List<PuzzleTheme> inGroup(ThemeGroup group) => [
    for (final t in all)
      if (t.group == group) t,
  ];
}

/// Which library themes practise what the user keeps getting wrong. Only
/// patterns the app can name are mapped; "other" slips have no theme.
///
/// Honest about what it is: a pointer to practice, never a claim that these
/// puzzles are the cure.
const Map<MistakeTag, List<String>> tagThemes = {
  MistakeTag.hangingPiece: ['hangingPiece'],
  MistakeTag.blunderedQueen: ['hangingPiece'],
  MistakeTag.missedCapture: ['hangingPiece', 'capturingDefender'],
  MistakeTag.missedMate: ['mateIn1', 'mateIn2', 'mateIn3'],
  MistakeTag.allowedMate: ['defensiveMove'],
  MistakeTag.missedFork: ['fork'],
  MistakeTag.allowedFork: ['fork', 'defensiveMove'],
  MistakeTag.kingSafety: ['exposedKing'],
  MistakeTag.openingDevelopment: ['opening'],
  MistakeTag.endgameSlip: ['endgame', 'pawnEndgame', 'rookEndgame'],
};

/// A card under "Recommended for you".
class ThemeRecommendation {
  const ThemeRecommendation({
    required this.themes,
    required this.title,
    this.tag,
    this.count = 0,
  });

  /// The Lichess theme names to practise; the first names the card.
  final List<String> themes;
  final String title;

  /// The weak spot behind it, or null for a starter suggestion.
  final MistakeTag? tag;

  /// How many times the user made that slip.
  final int count;

  String get key => themes.first;
}

/// Starter suggestions when the profile has too little to go on: three themes
/// that suit every player.
const starterThemes = ['hangingPiece', 'fork', 'mateIn1'];

/// Up to [limit] recommendations from the user's weak spots (most common first),
/// filled with starters when there are fewer. Two weak spots that lead to the
/// same first theme give one card, so the cards never repeat.
List<ThemeRecommendation> recommendThemes(
  List<TagCount> tags, {
  int limit = 3,
}) {
  final out = <ThemeRecommendation>[];
  final used = <String>{};
  for (final t in tags) {
    if (out.length >= limit) break;
    final themes = tagThemes[t.tag];
    if (themes == null || used.contains(themes.first)) continue;
    final first = PuzzleThemes.byName(themes.first);
    if (first == null) continue;
    used.add(themes.first);
    out.add(
      ThemeRecommendation(
        themes: themes,
        title: first.label,
        tag: t.tag,
        count: t.count,
      ),
    );
  }
  for (final name in starterThemes) {
    if (out.length >= limit) break;
    if (used.contains(name)) continue;
    final theme = PuzzleThemes.byName(name);
    if (theme == null) continue;
    used.add(name);
    out.add(ThemeRecommendation(themes: [name], title: theme.label));
  }
  return out;
}
