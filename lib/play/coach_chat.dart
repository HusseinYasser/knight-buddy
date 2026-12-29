import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../coach/move_caption.dart';
import '../coach/move_purpose.dart';
import '../coach/san_line.dart' show parseUciMove;
import '../learning/mistake_tag.dart';

/// What the coach says about one move of the user's.
class CoachRemark {
  const CoachRemark(this.text, {this.title, this.mark});

  /// The verdict in a word or two, such as "Good move"; null when the move
  /// gets none (a standard opening move).
  final String? title;
  final String text;
  final MoveMark? mark;

  bool get isWarning => switch (mark) {
    MoveMark.mistake || MoveMark.miss || MoveMark.blunder => true,
    _ => false,
  };
}

/// The words of the coach. Every sentence is about something the caller has
/// checked.
abstract final class CoachChat {
  static const greeting = 'Good luck, and have fun!';

  /// Why the user's move was good or bad. [caption] is the checked
  /// explanation from the game review, [slip] what [CoachChat.slip] has to say
  /// about a serious mistake, [bestSan] the engine's move and [bestDoes] what
  /// it does, [threat] what the coach can do now. Null when there is nothing
  /// worth saying.
  static CoachRemark? about(
    MoveReview review, {
    MoveCaption? caption,
    String? slip,
    String? bestSan,
    String? bestDoes,
    String? threat,
  }) {
    final mark = review.mark;
    final why = caption == null ? null : inMyWords(caption.text);
    final generic =
        why == null ||
        why.startsWith('The engine prefers') ||
        why.startsWith('The engine found');
    final does = bestDoes == null ? '.' : ': it $bestDoes.';
    final better = bestSan == null ? null : '$bestSan was better$does';
    final text = switch (review.quality) {
      MoveQuality.book => why,
      MoveQuality.best => why ?? 'The strongest move here.',
      MoveQuality.excellent => why ?? 'It gives nothing away.',
      MoveQuality.good => [
        ?why,
        bestSan == null
            ? 'A sound move.'
            : '${why == null ? 'Sound, but ' : ''}$bestSan was a little '
                  'stronger${why == null ? does : '.'}',
      ].join(' '),
      MoveQuality.inaccuracy =>
        generic || why.startsWith('A more accurate') ? better ?? why : why,
      MoveQuality.mistake || MoveQuality.blunder =>
        generic
            ? [slip ?? threat ?? 'That gives a lot away.', ?better].join(' ')
            : why,
    };
    if (text == null) return null;
    return CoachRemark(
      text,
      mark: mark,
      title: switch (mark) {
        null => null,
        MoveMark.brilliant => 'Brilliant!',
        MoveMark.great => 'Great move!',
        MoveMark.best => 'Best move',
        MoveMark.excellent => 'Excellent',
        MoveMark.good => 'Good move',
        MoveMark.inaccuracy => 'Inaccuracy',
        MoveMark.mistake => 'Mistake',
        MoveMark.miss => 'Missed chance',
        MoveMark.blunder => 'Blunder',
      },
    );
  }

  /// What the move [uci] does in the position [fen], to follow "it" or
  /// "which"; null when there is nothing worth saying.
  static String? does(String fen, String uci, {required Side you}) {
    final clauses = MovePurpose.compute(fen, uci, you: you);
    final says = [
      for (final c in clauses)
        if (!c.mergeOnly) c.thirdPersonBrief,
    ];
    return says.isEmpty ? null : inMyWords(says.first);
  }

  /// The review speaks of "your opponent"; here that is the coach.
  static String inMyWords(String text) => text
      .replaceAll("your opponent's", 'my')
      .replaceAll("Your opponent's", 'My')
      .replaceAll('your opponent', 'me');

  /// What went wrong with a serious mistake: [tag] as verified by
  /// [tagMistake], [after] the position it led to and the engine's [reply].
  /// Null when the tag alone explains nothing.
  static String? slip(
    MistakeTag tag, {
    required Position after,
    String? reply,
  }) {
    final move = reply == null ? null : parseUciMove(after, reply);
    final target = move is NormalMove ? after.board.pieceAt(move.to) : null;
    return switch (tag) {
      MistakeTag.hangingPiece when target != null && move is NormalMove =>
        'That lets me take your ${target.role.name} on ${move.to.name}.',
      MistakeTag.hangingPiece => 'That leaves something I can take.',
      MistakeTag.blunderedQueen => 'That lets me win your queen.',
      MistakeTag.missedCapture => 'You could have won a piece of mine there.',
      MistakeTag.missedMate => 'You had a forced checkmate there.',
      MistakeTag.allowedMate => 'That lets me force checkmate.',
      MistakeTag.missedFork =>
        'You could have attacked two of my pieces at once.',
      MistakeTag.allowedFork =>
        'That lets me attack two of your pieces at once.',
      MistakeTag.kingSafety => 'Now your king can no longer castle.',
      MistakeTag.openingDevelopment ||
      MistakeTag.endgameSlip ||
      MistakeTag.other => null,
    };
  }
}
