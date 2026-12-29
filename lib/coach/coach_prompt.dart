import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import 'chess_facts.dart';
import 'coach_request.dart';

/// The text sent to the language model.
class CoachPrompt {
  const CoachPrompt({required this.system, required this.user});

  final String system;
  final String user;
}

/// Turns a [CoachRequest] and its [ChessFacts] into a [CoachPrompt].
///
/// The model only explains: every board fact it may rely on is computed by
/// the app and listed in the message, and the system prompt forbids it from
/// going beyond them.
abstract final class CoachPromptBuilder {
  static const String systemPrompt = '''You are a friendly, patient chess coach explaining one move from a game to a beginner.

How to answer:
- Write 3 to 5 short sentences of plain text. No markdown, no headings, no bullet lists.
- Say WHY the move was good or bad. Talk about checks, captures, threats, pieces left hanging, forced replies and checkmates. Prefer concrete ideas over general principles.
- Use simple words. If you use a chess term (fork, pin, hanging), explain it in a few words the first time.
- When you name a move, copy it exactly from the notation you are given (for example "Bg4+"). Never invent, change or add moves, squares, pieces or evaluations that were not given to you.
- Only claim what the FACTS and the engine lines in the message support. If they do not explain why, say so honestly and describe what the engine prefers instead of guessing.
- Do not quote engine scores or percentages. Use plain words like winning, much better, equal or losing.
- Be encouraging. For a mistake, say what to look for next time. For a good move, say what it achieved.
- Do not repeat a whole engine line. Mention at most its first two or three moves.''';

  /// Builds the prompt, computing the facts first.
  static CoachPrompt buildFor(
    CoachRequest request, {
    bool addressPlayer = true,
  }) =>
      build(request, ChessFacts.compute(request), addressPlayer: addressPlayer);

  /// [addressPlayer] true: speak to the player who made the move ("you").
  /// False: describe the move in the third person (for an opponent's move).
  static CoachPrompt build(
    CoachRequest request,
    ChessFacts facts, {
    bool addressPlayer = true,
  }) {
    final moverName = request.mover == Side.white ? 'White' : 'Black';
    final b = StringBuffer()
      ..writeln('Audience: ${_audience(request.playerRating)}.')
      ..writeln(
        addressPlayer
            ? 'Talk directly to the player who made the move (say "you").'
            : 'This is a move by the opponent. Describe it in the third '
                  'person (say "$moverName").',
      )
      ..writeln()
      ..writeln('Position before the move (FEN): ${request.fenBefore}')
      ..writeln('Side that moved: $moverName')
      ..writeln('Move played: ${request.moveLabel}')
      ..writeln('Verdict: ${_verdict(request)}')
      ..writeln();

    if (request.bestMoveSan != null) {
      b.writeln(
        request.playedBest
            ? "The engine's best move: ${request.bestMoveSan} "
                  '(the move that was played)'
            : "The engine's best move: ${request.bestMoveSan}",
      );
      if (request.bestLineText.isNotEmpty) {
        b.writeln("The engine's best line: ${request.bestLineText}");
      }
    } else {
      b.writeln('The game was already over after this position.');
    }
    if (!request.playedBest && request.playedLineText.isNotEmpty) {
      b.writeln(
        "The engine's line after the move played: ${request.playedLineText}",
      );
    }
    b
      ..writeln(_swing(request, moverName))
      ..writeln()
      ..writeln('FACTS (computed by the app; do not claim anything else):');
    for (final fact in factLines(request, facts)) {
      b.writeln('- $fact');
    }
    b
      ..writeln()
      ..writeln(
        'Now explain this move following your instructions: '
        '${_task(request)}',
      );
    return CoachPrompt(system: systemPrompt, user: b.toString().trimRight());
  }

  /// The computed facts as plain sentences, most important first.
  static List<String> factLines(CoachRequest request, ChessFacts facts) {
    final mover = request.mover == Side.white ? 'White' : 'Black';
    final opponent = request.mover == Side.white ? 'Black' : 'White';
    final lines = <String>[];

    lines.add(
      'The move played, ${facts.played.san}, ${describeMove(facts.played)}.',
    );
    if (facts.playedIsBest) {
      lines.add("It is the engine's best move.");
    } else if (facts.best != null) {
      lines.add(
        "The engine's best move, ${facts.best!.san}, "
        '${describeMove(facts.best!)}.',
      );
    }

    if (facts.bestForcesMateIn != null && !facts.playedIsBest) {
      lines.add(
        'After the best move $mover has a forced checkmate in '
        '${_moves(facts.bestForcesMateIn!)}.',
      );
    } else if (facts.bestForcesMateIn != null) {
      lines.add(
        'After this move $mover has a forced checkmate in '
        '${_moves(facts.bestForcesMateIn!)}.',
      );
    }
    if (facts.playedKeepsMateIn != null && !facts.playedIsBest) {
      lines.add(
        'After the move played $mover still has a forced checkmate in '
        '${_moves(facts.playedKeepsMateIn!)}, but it is slower.',
      );
    }
    if (facts.playedAllowsMateIn != null) {
      lines.add(
        'After the move played $opponent has a forced checkmate in '
        '${_moves(facts.playedAllowsMateIn!)}.',
      );
    }

    for (final t in facts.moverThreatenedBefore.take(3)) {
      lines.add('Before the move, $mover\'s ${_threat(t)}.');
    }
    if (facts.best?.givesCheck == true &&
        facts.moverThreatenedBefore.isNotEmpty &&
        !facts.best!.isCheckmate) {
      lines.add(
        'The best move is a check, so $opponent must answer the check and '
        'cannot capture the attacked piece first.',
      );
    }
    for (final t in facts.opponentHangingBefore.take(3)) {
      lines.add('Before the move, $opponent\'s ${_threat(t)}.');
    }
    for (final t in facts.moverHangingAfter.take(3)) {
      lines.add('After the move played, $mover\'s ${_threat(t)}.');
    }
    if (facts.played.givesCheck &&
        facts.moverHangingAfter.isNotEmpty &&
        !facts.played.isCheckmate) {
      lines.add(
        'The move played is a check, so $opponent must answer it before '
        'capturing anything.',
      );
    }
    return lines;
  }

  /// A short description of a move, e.g. `is a check, so Black has only one
  /// legal reply`. Always starts with a verb so it follows "the move, X,".
  static String describeMove(MoveFacts m) {
    final parts = <String>[];
    if (m.isCastle) parts.add('castles');
    if (m.captured != null) {
      parts.add(
        'captures a ${m.captured!.name}${m.isEnPassant ? ' en passant' : ''}',
      );
    }
    if (m.promotion != null) {
      parts.add('promotes the pawn to a ${m.promotion!.name}');
    }
    if (m.isCheckmate) {
      parts.add('is checkmate');
    } else if (m.givesCheck) {
      parts.add(
        m.opponentReplies == 1
            ? 'gives check and the opponent has only one legal reply'
            : 'gives check',
      );
    }
    if (parts.isEmpty) {
      parts.add(
        'moves a ${m.piece.name} from ${m.from.name} to ${m.to.name} '
        '(no capture, no check)',
      );
    } else if (m.captured == null && m.promotion == null && !m.isCastle) {
      parts.insert(
        0,
        'moves a ${m.piece.name} from ${m.from.name} to ${m.to.name}',
      );
    }
    return parts.join(' and ').replaceFirst(' and gives', ', gives');
  }

  static String _threat(PieceThreat t) {
    final attackers = t.attackers
        .map((r) => 'a ${r.name}')
        .toSet()
        .join(' and ');
    final state = t.defended
        ? 'but is worth more than the attacker'
        : 'and is not defended';
    return '${t.role.name} on ${t.square.name} is attacked by $attackers $state';
  }

  static String _moves(int n) => n == 1 ? '1 move' : '$n moves';

  static String _audience(int? rating) {
    if (rating == null) return 'a beginner (around 600 rating)';
    if (rating < 800) return 'a beginner (about $rating rating)';
    if (rating < 1400) {
      return 'an improving club player (about $rating rating)';
    }
    return 'an experienced player (about $rating rating); you may use '
        'normal chess terms';
  }

  static String _verdict(CoachRequest r) {
    if (r.special case final s?) {
      final other =
          'the next best move leaves ${(s.otherWinChance * 100).round()}%';
      return s.mark == MoveMark.brilliant
          ? 'Brilliant move: a sound sacrifice of the ${s.sacrificed!.name}'
          : 'Great move: critical, $other';
    }
    final label = switch (r.quality) {
      MoveQuality.best => 'Best move',
      MoveQuality.excellent => 'Excellent move',
      MoveQuality.good => 'Good move',
      MoveQuality.inaccuracy => 'Inaccuracy',
      MoveQuality.mistake => 'Mistake',
      MoveQuality.blunder => 'Blunder',
      MoveQuality.book => 'Standard opening move',
    };
    return r.isMiss ? '$label, and a missed chance' : label;
  }

  static String _swing(CoachRequest r, String mover) {
    final best = (r.bestWinChance * 100).round();
    final played = (r.playedWinChance * 100).round();
    final drop = (r.winLoss * 100).round();
    final text = drop < 1
        ? 'essentially no change'
        : 'a drop of $drop percentage points';
    return 'Winning chances for $mover: $best% with the best move, $played% '
        'after the move played ($text).';
  }

  static String _task(CoachRequest r) {
    if (r.playedBest || r.quality == MoveQuality.best) {
      return 'say why this move is good and what it achieves.';
    }
    if (r.quality == MoveQuality.book) {
      return 'say in one short sentence what the move does; do not praise it, '
          'do not name the opening.';
    }
    if (r.quality == MoveQuality.excellent || r.quality == MoveQuality.good) {
      return 'say what is fine about the move and what the engine would '
          'prefer, briefly.';
    }
    return 'say what went wrong with the move played, what the best move '
        'does better, and what to look for next time.';
  }
}
