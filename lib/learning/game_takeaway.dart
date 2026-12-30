import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import '../coach/chess_facts.dart' show pieceValue;
import '../coach/san_line.dart' show parseUciMove;
import 'game_profile.dart';
import 'mistake_tag.dart';

/// A habit that helps against one kind of mistake.
///
/// [_happened] says what the board and the engine prove, never more; [habit] is something to
/// do before a move, not a rule about what to play.
enum Lesson {
  missedMate(
    'Look at every check',
    'you had a forced checkmate and let it go',
    'When you are attacking, look at every check before you move.',
  ),
  allowedMate(
    'Watch your king',
    'your move let your opponent force checkmate',
    'Before each move, look at the checks your opponent would have after it.',
  ),
  fork(
    'Look for double attacks',
    'one move of yours could have attacked two pieces at once',
    'Look for squares from which one piece attacks two of theirs.',
  ),
  allowedFork(
    'Watch out for double attacks',
    'your opponent could attack two of your pieces at once',
    'Before each move, check whether one piece could attack two of yours.',
  ),
  protect(
    'Look after your pieces',
    'your move let your opponent win something',
    'Before each move, check what your opponent could take or attack after it.',
  ),
  capture(
    'Look for what you can win',
    'you could have won something and played another move',
    'Before each move, look at everything you can take or attack.',
  ),
  castle(
    'Keep your king at home',
    'your king moved and lost the right to castle',
    'When you still can, castle before you move your king.',
  );

  const Lesson(this.title, this._happened, this.habit);

  final String title;
  final String _happened;
  final String habit;

  /// A checkmate further away than this is not something to spot.
  static const maxMate = 3;

  /// How far (in half-moves) a win of pieces may be to count as something to
  /// spot: your own next two moves, or the opponent's next two after yours (the move played counts
  /// as one). Each includes the answer to the second move: a trade is only
  /// over once it was taken back.
  static const _farWin = 4;
  static const _farLoss = 5;

  /// The one thing [m] teaches, or null when nothing can be shown. What went
  /// wrong on the board comes first: a move that loses a queen is about the
  /// queen, even if it also passed up a pawn.
  static Lesson? of(FlaggedMove m) {
    final reason = m.reason;
    final matedIn = reason?.matedIn;
    if (matedIn != null) return matedIn <= maxMate ? allowedMate : null;
    final mate = m.mateIn;
    if (mate != null && m.tags.contains(MistakeTag.missedMate)) {
      return mate <= maxMate ? missedMate : null;
    }

    final loses = reason?.loses;
    final lost = loses == null || loses.plies > _farLoss ? 0 : loses.net;
    final wins = reason?.wins;
    // Only what the move played did not win as well.
    final missed = wins == null || wins.plies > _farWin
        ? 0
        : math.max(0, wins.net - _taken(m));
    if (lost > 0 && lost >= missed) {
      return m.tags.contains(MistakeTag.allowedFork) ? allowedFork : protect;
    }
    if (missed > 0) {
      return m.tags.contains(MistakeTag.missedFork) ? fork : capture;
    }
    // Something was lost, but too deep to spot.
    if (loses != null || wins != null) return null;
    return m.tags.contains(MistakeTag.kingSafety) ? castle : null;
  }

  /// "3 times, your move let your opponent win something."
  String happened(int times) => switch (times) {
    1 => 'Once, $_happened.',
    2 => 'Twice, $_happened.',
    _ => '$times times, $_happened.',
  };
}

/// What the move played took, in points.
int _taken(FlaggedMove m) {
  final move = Move.parse(m.playedUci);
  if (move is! NormalMove) return 0;
  final board = Setup.parseFen(m.fenBefore).board;
  final target = board.pieceAt(move.to);
  if (target != null) {
    return target.color == m.color ? 0 : pieceValue(target.role);
  }
  final enPassant =
      board.roleAt(move.from) == Role.pawn && move.from.file != move.to.file;
  return enPassant ? 1 : 0;
}

/// The first piece the opponent takes after [m], and where it stood: two
/// mistakes in a row that leave the same piece there are one lesson.
(Role, Square)? _firstLost(FlaggedMove m) {
  Position pos = Chess.fromSetup(Setup.parseFen(m.fenBefore));
  for (final uci in [m.playedUci, ...m.replyPv]) {
    final move = parseUciMove(pos, uci);
    if (move is! NormalMove) return null;
    final target = pos.board.pieceAt(move.to);
    if (pos.turn != m.color && target != null && target.color == m.color) {
      return (target.role, move.to);
    }
    pos = pos.play(move);
  }
  return null;
}

/// What one side can take away from one game: a single lesson, and the move
/// that cost the most.
class GameTakeaway {
  const GameTakeaway._({
    required this.mistakes,
    this.lesson,
    this.times = 0,
    this.costliest,
    this.tooShort = false,
  });

  /// No mistakes, but hardly any moves either.
  final bool tooShort;

  /// Mistakes, blunders and misses in the game.
  final int mistakes;

  /// The kind of mistake that cost the most, or null when none stands out.
  final Lesson? lesson;

  /// How often [lesson] applied.
  final int times;

  /// The move that lost the most winning chances; null without mistakes.
  final FlaggedMove? costliest;

  factory GameTakeaway.of(GameProfile game) {
    // A short checkmate let go is worth a look even when the game stayed won.
    bool shortMate(FlaggedMove m) =>
        m.tags.contains(MistakeTag.missedMate) &&
        (m.mateIn ?? 99) <= Lesson.maxMate;
    final moves = [
      for (final m in [...game.flagged, ...game.missedMates])
        if (m.serious || shortMate(m)) m,
    ]..sort((a, b) => a.ply.compareTo(b.ply));
    final mistakes = moves.where((m) => m.serious).length;
    if (moves.isEmpty) {
      return GameTakeaway._(
        mistakes: 0,
        tooShort: game.userMoves < _enoughMoves,
      );
    }
    final costliest = moves.reduce((a, b) => b.winLoss > a.winLoss ? b : a);

    final times = <Lesson, int>{};
    final cost = <Lesson, double>{};
    final lastLost = <(Role, Square), int>{};
    for (final m in moves) {
      final lesson = Lesson.of(m);
      if (lesson == null) continue;
      cost[lesson] = (cost[lesson] ?? 0) + m.winLoss;
      if (lesson == Lesson.protect) {
        final piece = _firstLost(m);
        final before = piece == null ? null : lastLost[piece];
        if (piece != null) lastLost[piece] = m.ply;
        // Still the same piece, a move or two later.
        if (before != null && m.ply - before <= 4) continue;
      }
      times[lesson] = (times[lesson] ?? 0) + 1;
    }
    // One small slip is not the story of the game when another move, that
    // teaches nothing, decided it.
    final main = Lesson.of(costliest);
    Lesson? best;
    for (final l in cost.keys) {
      if (times[l]! < 2 && l != main) continue;
      if (best == null || cost[l]! > cost[best]!) best = l;
    }
    return GameTakeaway._(
      mistakes: mistakes,
      lesson: best,
      times: times[best] ?? 0,
      costliest: costliest,
    );
  }

  /// With fewer moves than this, a clean game says nothing.
  static const _enoughMoves = 5;

  String get title => costliest == null
      ? (tooShort ? 'A very short game' : 'Well played!')
      : lesson?.title ?? 'One move to remember';

  String get text {
    if (costliest == null) {
      return tooShort
          ? 'There were too few moves to learn something from.'
          : 'You made no mistakes or blunders in this game.';
    }
    if (lesson case final l?) return '${l.happened(times)} ${l.habit}';
    return 'This move cost you more than any other. Take another look at it.';
  }
}
