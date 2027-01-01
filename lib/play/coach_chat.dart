import 'package:dartchess/dartchess.dart' show Side;

import '../analysis/move_review.dart';
import '../coach/move_caption.dart';
import '../coach/move_purpose.dart';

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

  /// Why the user's move was good or bad. [caption] is the checked explanation
  /// from the game review, [bestSan] the engine's move and [bestDoes] what it
  /// does. Null when there is nothing worth saying.
  static CoachRemark? about(
    MoveReview review, {
    MoveCaption? caption,
    String? bestSan,
    String? bestDoes,
  }) {
    final mark = review.mark;
    final why = caption == null ? null : inMyWords(caption.text);
    final does = bestDoes == null ? '.' : ': it $bestDoes.';
    final text = switch (review.quality) {
      MoveQuality.best => why ?? 'The strongest move here.',
      MoveQuality.excellent => why ?? 'It gives nothing away.',
      MoveQuality.good => [
        ?why,
        bestSan == null
            ? 'A sound move.'
            : '${why == null ? 'Sound, but ' : ''}$bestSan was a little '
                  'stronger${why == null ? does : '.'}',
      ].join(' '),
      // What was wrong is said in the same words as in the review.
      MoveQuality.book ||
      MoveQuality.inaccuracy ||
      MoveQuality.mistake ||
      MoveQuality.blunder => why,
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
}
