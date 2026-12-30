import 'game_profile.dart';
import 'mistake_tag.dart';

/// A habit that helps against one kind of mistake.
///
/// [_happened] says what the board and the engine prove, never more; [habit] is something to
/// do before a move, not a rule about what to play.
enum Lesson {
  // The most telling first: it wins when two explain the same moves.
  missedMate(
    'Look at every check',
    'you had a forced checkmate and let it go',
    'When you are attacking, look at every check before you move.',
    {MistakeTag.missedMate},
  ),
  allowedMate(
    'Watch your king',
    'your move let your opponent force checkmate',
    'Before each move, look at the checks your opponent would have after it.',
    {MistakeTag.allowedMate},
  ),
  fork(
    'Look for double attacks',
    'one move of yours could have attacked two pieces at once',
    'Look for squares from which one piece attacks two of theirs.',
    {MistakeTag.missedFork},
  ),
  allowedFork(
    'Watch out for double attacks',
    'your opponent could attack two of your pieces at once',
    'Before each move, check whether one piece could attack two of yours.',
    {MistakeTag.allowedFork},
  ),
  protect(
    'Look after your pieces',
    'your move let your opponent win something',
    'Before each move, check what your opponent could take or attack after it.',
    {MistakeTag.hangingPiece, MistakeTag.blunderedQueen},
  ),
  capture(
    'Look for what you can win',
    'you could have won something and played another move',
    'Before each move, look at everything you can take or attack.',
    {MistakeTag.missedCapture},
  ),
  castle(
    'Keep your king at home',
    'your king moved and lost the right to castle',
    'When you still can, castle before you move your king.',
    {MistakeTag.kingSafety},
  );

  const Lesson(this.title, this._happened, this.habit, this.tags);

  final String title;
  final String _happened;
  final String habit;
  final Set<MistakeTag> tags;

  /// How far ahead (in half-moves) a win of pieces still counts as something
  /// to spot: the opponent's or your next two moves.
  static const maxPlies = 3;

  /// Whether this explains [m]: by its pattern, or because the engine's line
  /// wins or loses pieces within [maxPlies].
  bool explains(FlaggedMove m) =>
      m.tags.any(tags.contains) ||
      switch (this) {
        protect => (m.reason?.loses?.plies ?? 99) <= maxPlies,
        capture => (m.reason?.wins?.plies ?? 99) <= maxPlies,
        _ => false,
      };

  /// "3 times, your move let your opponent win something."
  String happened(int times) => switch (times) {
    1 => 'Once, $_happened.',
    2 => 'Twice, $_happened.',
    _ => '$times times, $_happened.',
  };
}

/// What one side can take away from one game: a single lesson, and the move
/// that cost the most.
class GameTakeaway {
  const GameTakeaway._({
    required this.mistakes,
    this.lesson,
    this.times = 0,
    this.costliest,
  });

  /// Mistakes, blunders and misses in the game.
  final int mistakes;

  /// The kind of mistake that cost the most, or null when none stands out.
  final Lesson? lesson;

  /// How often [lesson] applied.
  final int times;

  /// The move that lost the most winning chances; null without mistakes.
  final FlaggedMove? costliest;

  factory GameTakeaway.of(GameProfile game) {
    final serious = [
      for (final m in game.flagged)
        if (m.serious) m,
    ];
    if (serious.isEmpty) return const GameTakeaway._(mistakes: 0);
    final costliest = serious.reduce((a, b) => b.winLoss > a.winLoss ? b : a);

    Lesson? lesson;
    var times = 0;
    var most = 0.0;
    for (final l in Lesson.values) {
      final hits = [
        for (final m in serious)
          if (l.explains(m)) m,
      ];
      final cost = hits.fold(0.0, (sum, m) => sum + m.winLoss);
      // One small slip is not the story of the game when another move, of no
      // known kind, decided it.
      final standsOut = hits.length > 1 || hits.contains(costliest);
      if (standsOut && cost > most) {
        lesson = l;
        times = hits.length;
        most = cost;
      }
    }
    return GameTakeaway._(
      mistakes: serious.length,
      lesson: lesson,
      times: times,
      costliest: costliest,
    );
  }

  String get title =>
      mistakes == 0 ? 'Well played!' : lesson?.title ?? 'One move to remember';

  String get text {
    if (mistakes == 0) return 'You made no mistakes or blunders in this game.';
    if (lesson case final l?) return '${l.happened(times)} ${l.habit}';
    return 'No single habit explains this game. This move cost you the most:';
  }
}
