import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../analysis/special_moves.dart';
import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/parsed_game.dart';
import 'chess_facts.dart';
import 'coach_request.dart';
import 'mistake_reason.dart';
import 'move_purpose.dart';
import 'san_line.dart';

/// How a caption should feel: what the colour and wording signal.
enum CaptionTone { praise, neutral, note, problem }

/// A short, plain-English sentence or two about one move.
class MoveCaption {
  const MoveCaption(this.text, this.tone, {this.vague = false});

  final String text;
  final CaptionTone tone;

  /// Says that a move was a mistake, but not what was wrong with it.
  final bool vague;

  @override
  String toString() => '${tone.name}: $text';
}

/// Writes the caption for a move from facts worked out on the board and the
/// engine's existing review of it. Deterministic, offline, no AI.
///
/// Rules of the house:
///  * every claim is computed true in the position or comes from the engine
///    (a forced mate, the engine's reply). If nothing concrete is found it says
///    how the game changed ("You were winning, and after X ...") and does not
///    invent a reason;
///  * a bad move is never praised: mistakes and blunders lead with the problem;
///  * the move's quality is read from the [MoveReview], never recomputed;
///  * no opening names, no engine numbers, no jargon.
class MoveCaptioner {
  const MoveCaptioner({this.you});

  /// The side the viewer is playing from (the bottom of the board). That
  /// side's moves are described as "You ...", the other as "Your opponent ...".
  /// When null the sides are called White and Black.
  final Side? you;

  /// The caption for the move at [ply] (1-based), or null when there is
  /// nothing worth saying (a quiet move that was simply the best one, or a
  /// ply outside the game). Works while the analysis is still running: with no
  /// [review] the caption only describes the move.
  MoveCaption? forPly({
    required ParsedGame game,
    required List<PositionEval?> evals,
    required int ply,
    MoveReview? review,
  }) {
    if (ply < 1 || ply > game.plies.length) return null;
    final played = game.plies[ply - 1];
    final fenBefore = ply == 1 ? game.startFen : game.plies[ply - 2].fenAfter;
    final mover = game.moverOf(ply);
    // Castling is "king takes rook" internally; the UCI text is what the rest
    // of the coach code speaks.
    final uci = played.move.uci;

    if (review == null) {
      return purposeOnly(fenBefore: fenBefore, uci: uci, mover: mover);
    }
    final request = CoachRequest.fromAnalysis(
      game: game,
      evals: evals,
      ply: ply,
      review: review,
    );
    if (request == null) {
      return purposeOnly(fenBefore: fenBefore, uci: uci, mover: mover);
    }
    final reply = ply < evals.length ? evals[ply] : null;
    final pv = reply == null || reply.lines.isEmpty
        ? const <String>[]
        : reply.lines.first.pv;
    return fromRequest(
      request,
      replyUci: pv.isEmpty ? null : pv.first,
      bestLine: evals[ply - 1]?.lines.firstOrNull?.pv ?? const [],
      replyLine: pv,
    );
  }

  /// A caption that only says what the move does (no review yet), or null for
  /// a move with nothing worth saying.
  MoveCaption? purposeOnly({
    required String fenBefore,
    required String uci,
    required Side mover,
  }) {
    final say = _say(MovePurpose.compute(fenBefore, uci, you: you), mover);
    return say == null ? null : MoveCaption(say, CaptionTone.neutral);
  }

  /// The caption for a reviewed move, or null when there is nothing worth
  /// saying. [replyUci] is the engine's best reply to the move that was
  /// played, when known. [bestLine] and [replyLine] are its lines from before
  /// and after that move, for a reason that takes a few moves to see.
  ///
  /// Length: a best or good move gets one short sentence (two when a faster
  /// mate existed); an inaccuracy gets what it did and the better move; a
  /// mistake, blunder or miss gets at most two sentences (what went wrong,
  /// then the better move). Opponent moves are never praised.
  MoveCaption? fromRequest(
    CoachRequest r, {
    String? replyUci,
    List<String> bestLine = const [],
    List<String> replyLine = const [],
  }) {
    final ChessFacts facts;
    try {
      facts = ChessFacts.compute(r);
    } on ArgumentError {
      return purposeOnly(
        fenBefore: r.fenBefore,
        uci: r.playedUci,
        mover: r.mover,
      );
    }
    final clauses = MovePurpose.compute(r.fenBefore, r.playedUci, you: you);
    final names = _Names(you, r.mover);
    final fasterMate = _fasterMate(facts);

    if (names.isYou) {
      final special = _special(r, facts);
      if (special != null) return MoveCaption(special, CaptionTone.praise);
    }

    MistakeReason? whyWorse() => MistakeReason.of(
      fenBefore: r.fenBefore,
      playedUci: r.playedUci,
      bestLine: bestLine,
      replyLine: replyLine,
      cpBefore: scoreFor(r.scoreBefore, r.mover),
      cpAfter: scoreFor(r.scoreAfter, r.mover),
      you: you,
    );

    switch (r.quality) {
      case MoveQuality.best:
      case MoveQuality.excellent:
      case MoveQuality.good:
        final say = _say(clauses, r.mover);
        final text = [?say, ?fasterMate].join(' ');
        if (text.isEmpty) return null;
        // Only your own best moves are praised, and only when the sentence
        // itself says why.
        final praise =
            r.quality == MoveQuality.best && names.isYou && say != null;
        return MoveCaption(
          text,
          praise ? CaptionTone.praise : CaptionTone.neutral,
        );
      case MoveQuality.book:
        // Many openings are equally good: no praise, no names, no label.
        // Just what the move does, when there is something worth saying.
        final say = _say(clauses, r.mover);
        return say == null ? null : MoveCaption(say, CaptionTone.neutral);
      case MoveQuality.inaccuracy:
        final say = _say(
          clauses.where((c) => c.topic != 'passed').toList(),
          r.mover,
          allowAlso: false,
        );
        final why = whyWorse();
        final concrete = _reasons(
          r,
          facts,
          names,
          replyUci,
          wins: why?.wins,
          bestLine: bestLine,
          wantLost: false,
        ).firstOrNull;
        final best = r.bestMoveSan;
        // Both together are too much for the coach's two lines.
        final idea = say == null ? why?.idea ?? _aim(r) : null;
        final tail =
            concrete ??
            (best == null
                ? 'There was a more accurate move.'
                : 'A more accurate move was $best'
                      '${idea == null ? '.' : ': it $idea.'}');
        return MoveCaption(
          [?say, tail].join(' '),
          r.isMiss ? CaptionTone.problem : CaptionTone.note,
        );
      case MoveQuality.mistake:
      case MoveQuality.blunder:
        final why = whyWorse();
        final reasons = _reasons(
          r,
          facts,
          names,
          replyUci,
          wins: why?.wins,
          bestLine: bestLine,
          replyLine: replyLine,
          // Not when the better move loses the same piece.
          wantLost: why?.avoids ?? true,
          minCaptureValue: 3,
        );
        final best = r.bestMoveSan;
        // How the better move helps, where that is known.
        final better =
            why?.better(you: you) ??
            (best == null ? null : 'A better move was $best.');
        if (reasons.isEmpty) {
          final explains = why != null && why.explains;
          final standing = MistakeReason.standingText(
            r.playedSan,
            r.mover,
            r.bestWinChance,
            r.playedWinChance,
            you: you,
          );
          var problem = explains ? why.problem(you: you) : standing;
          var advice = better;
          // The coach has two lines: what was wrong comes first, then what the
          // better move does.
          if (why?.idea != null && problem.length > _shortProblem) {
            if (why!.threat != null) {
              advice = 'A better move was $best.';
            } else {
              problem =
                  '${r.playedSan} made ${names.isYou ? 'your' : 'the'} '
                  'position worse.';
            }
          }
          return MoveCaption(
            [problem, ?advice].join(' '),
            CaptionTone.problem,
            vague: !explains,
          );
        }
        // At most two sentences: the problem, then the better move (or, if
        // the problem already names it, the next problem).
        final first = reasons.first;
        final names2 = best != null && first.contains(best);
        final second = names2 ? reasons.elementAtOrNull(1) : better;
        return MoveCaption([first, ?second].join(' '), CaptionTone.problem);
    }
  }

  /// A problem longer than this leaves no room for a better move explained.
  static const _shortProblem = 45;

  /// What the more accurate move is for, when it follows a rule for good play:
  /// it castles, develops a piece, takes the center or pushes a passed pawn.
  String? _aim(CoachRequest r) {
    final best = r.bestMoveUci;
    if (best == null) return null;
    for (final c in MovePurpose.compute(r.fenBefore, best, you: you)) {
      if (const {'castle', 'develop', 'center', 'passed'}.contains(c.topic)) {
        return c.thirdPerson;
      }
    }
    return null;
  }

  /// [score] in centipawns for [side], at most 1000 (a forced mate).
  static int scoreFor(Score score, Side side) {
    final mate = score.mate;
    final white = mate == null
        ? score.cp!.clamp(-1000, 1000)
        : (mate == 0 ? score.winner == Side.white : mate > 0)
        ? 1000
        : -1000;
    return side == Side.white ? white : -white;
  }

  /// Why your move is great or brilliant, in one sentence that the engine's
  /// numbers bear out.
  static String? _special(CoachRequest r, ChessFacts facts) {
    final s = r.special;
    if (s == null) return null;
    final now = Standing.of(r.playedWinChance);
    if (s.sacrificed case final piece?) {
      final offer = 'You offer your ${piece.name}';
      if (facts.playedKeepsMateIn != null) return '$offer to force checkmate.';
      return now == Standing.winning
          ? '$offer, and you are winning even if it is taken.'
          : '$offer, and it holds up even if it is taken.';
    }
    if (now.index > Standing.of(s.otherWinChance).index) {
      if (s.punishes) {
        return now == Standing.winning
            ? 'The only move that makes the most of the mistake.'
            : 'The only move that uses the mistake to get back in the game.';
      }
      if (now == Standing.winning) {
        return 'The only move that keeps your advantage.';
      }
      if (now == Standing.equal) return 'The only move that keeps you level.';
    }
    return 'The only good move here: all others are clearly worse.';
  }

  /// "Bg4+ mated faster, in 2 moves." when the move played still mates but
  /// slower than the engine's move.
  String? _fasterMate(ChessFacts facts) {
    final best = facts.best;
    final fast = facts.bestForcesMateIn;
    final slow = facts.playedKeepsMateIn;
    if (best == null || fast == null || slow == null) return null;
    if (facts.playedIsBest || slow <= fast) return null;
    if (fast > MistakeReason.maxMate) return null;
    return '${best.san} mated faster, in $fast '
        '${fast == 1 ? 'move' : 'moves'}.';
  }

  /// A shorter line than this stops before the answer to a capture, so it
  /// cannot tell a trade from a win; then only the board is judged.
  static const _enoughLine = 3;

  /// The concrete problems with the move played, most important first. Each is
  /// a full sentence and each is true by computation or by the engine's line.
  List<String> _reasons(
    CoachRequest r,
    ChessFacts facts,
    _Names names,
    String? replyUci, {
    LineOutcome? wins,
    List<String> bestLine = const [],
    List<String> replyLine = const [],
    bool wantLost = true,
    int minCaptureValue = 1,
  }) {
    final out = <String>[];
    final best = facts.best;
    final bestSan = r.bestMoveSan ?? best?.san;

    // 1. The move lets the opponent force checkmate.
    final allowed = facts.playedAllowsMateIn;
    if (allowed != null && allowed <= MistakeReason.maxMate) {
      out.add(
        allowed == 1
            ? 'This lets ${names.opponent} checkmate next move.'
            : 'This lets ${names.opponent} force checkmate in $allowed moves.',
      );
    }

    // 2. A forced checkmate was available and the move played gave it up.
    final mate = facts.bestForcesMateIn;
    if (mate != null &&
        mate <= MistakeReason.maxMate &&
        best != null &&
        facts.playedKeepsMateIn == null) {
      final how = best.isCheckmate
          ? '$bestSan was checkmate.'
          : best.givesCheck
          ? '$bestSan is check'
                '${best.opponentReplies == 1 ? ', and the king has only one legal reply.' : '.'}'
          : '$bestSan was the move.';
      out.add(
        'Missed a forced checkmate'
        '${mate > 1 ? ' in $mate moves' : ''}: $how',
      );
    }

    final after = _tryPosition(r.fenAfter);

    // 3. The engine's reply wins material: it takes a piece that the mover
    // cannot take back, or takes one worth more than the taker.
    if (wantLost && replyUci != null && after != null) {
      final move = parseUciMove(after, replyUci);
      if (move != null) {
        final reply = MoveFacts.compute(after, move);
        final taken = reply.captured;
        final playedTook = facts.played.captured;
        if (taken != null &&
            pieceValue(taken) >= 3 &&
            pieceValue(taken) >
                (playedTook == null ? 0 : pieceValue(playedTook))) {
          final next = after.play(move);
          final canTakeBack = next.legalMoves.values.any(
            (to) => to.has(reply.to),
          );
          // Played out, the opponent must really come out ahead: a queen for
          // a queen is a trade, wherever the second one is taken.
          final ahead =
              replyLine.length < _enoughLine ||
              winsBy(
                    after,
                    replyLine.take(MistakeReason.maxLine).toList(),
                    after.turn,
                  ) !=
                  null;
          if (ahead &&
              (!canTakeBack || pieceValue(taken) > pieceValue(reply.piece))) {
            out.add(
              names.opponentIsYou
                  ? 'This lets you play ${reply.san}, taking ${names.owns} '
                        '${taken.name}.'
                  : 'This allows ${reply.san}, which takes ${names.owns} '
                        '${taken.name}.',
            );
          }
        }
      }
    }

    // 4. A free capture was there to take.
    if (best != null && best.isCapture) {
      for (final t in facts.opponentHangingBefore) {
        if (t.square != best.to) continue;
        // A lone pawn can't explain a mistake or a blunder.
        if (pieceValue(t.role) < minCaptureValue) break;
        // Played out, it must really win that much: not when it is a trade,
        // or when the move played took as much.
        final worth =
            pieceValue(t.role) - (t.defended ? pieceValue(best.piece) : 0);
        final took = facts.played.captured;
        if (took != null && pieceValue(took) >= pieceValue(t.role)) break;
        if (bestLine.length >= _enoughLine &&
            (wins == null || wins.net < worth)) {
          break;
        }
        out.add(
          t.defended
              ? '$bestSan would have won a ${t.role.name} with a '
                    '${best.piece.name}, a cheaper piece.'
              : '$bestSan would have won an undefended ${t.role.name}.',
        );
        break;
      }
    }
    return out;
  }

  /// The short sentence for what a move does, or null when there is nothing
  /// worth saying (a quiet move, or only things the board already shows).
  ///
  /// One clause is said on its own with its subject ("You claim space in the
  /// center."). Two are merged when short ("Saves your bishop and develops the
  /// knight."). Otherwise the second is dropped unless it is a check or an
  /// attack on an unprotected piece, which follow as "It also ...".
  String? _say(List<Clause> clauses, Side mover, {bool allowAlso = true}) {
    final worthy = clauses.where((c) => !c.mergeOnly).toList();
    if (worthy.isEmpty) return null;
    final names = _Names(you, mover);
    final primary = worthy.first;

    String alone(Clause c) => names.isYou
        ? '${names.subject} ${c.verb} ${c.rest}.'
        : '${names.subject} ${c.thirdPerson}.';

    Clause? extra;
    for (final c in clauses) {
      if (identical(c, primary) || c.topic == primary.topic) continue;
      if (c.priority < 45) continue;
      extra = c;
      break;
    }
    // Checkmate says it all.
    if (extra == null || primary.topic == 'mate') return alone(primary);

    final (a, b) = primary.priority >= extra.priority
        ? (primary, extra)
        : (extra, primary);
    final merged = '${_cap(a.thirdPersonBrief)} and ${b.thirdPersonBrief}.';
    if (merged.length <= 72) return merged;

    final worthAlso =
        extra.topic == 'check' ||
        (extra.topic == 'attack' && extra.rest.contains('which nothing'));
    if (allowAlso && worthAlso) {
      return '${alone(primary)} It also ${extra.thirdPerson}.';
    }
    return alone(primary);
  }

  static Position? _tryPosition(String fen) {
    try {
      return Chess.fromSetup(Setup.parseFen(fen));
    } on Object {
      return null;
    }
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Who is who in the sentence, from the viewer's side.
class _Names {
  _Names(this.you, this.mover);

  final Side? you;
  final Side mover;

  bool get isYou => you != null && mover == you;

  /// "You", "Your opponent" or "White"/"Black".
  String get subject {
    if (isYou) return 'You';
    if (you != null) return 'Your opponent';
    return mover == Side.white ? 'White' : 'Black';
  }

  /// "your", "your opponent's", "White's".
  String get owns {
    if (isYou) return 'your';
    if (you != null) return "your opponent's";
    return mover == Side.white ? "White's" : "Black's";
  }

  bool get opponentIsYou => you != null && mover.opposite == you;

  /// The side the mover is playing against: "you", "your opponent", "Black".
  String get opponent {
    final other = mover.opposite;
    if (you != null && other == you) return 'you';
    if (you != null) return 'your opponent';
    return other == Side.white ? 'White' : 'Black';
  }
}
