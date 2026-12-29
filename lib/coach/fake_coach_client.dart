import 'package:dartchess/dartchess.dart';

import 'chess_facts.dart';
import 'coach_client.dart';
import 'coach_prompt.dart';
import 'coach_request.dart';

/// A coach that needs no network or key: it builds a short explanation from
/// the computed facts. Used by tests and for developing the UI.
class FakeCoachClient implements CoachClient {
  FakeCoachClient({this.delay = Duration.zero, this.failWith});

  /// How long each answer takes.
  final Duration delay;

  /// If set, every call throws this.
  final CoachException? failWith;

  /// Every request received, in order.
  final List<CoachRequest> requests = [];

  int get calls => requests.length;

  @override
  Future<CoachExplanation> explain(CoachRequest request) async {
    requests.add(request);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final error = failWith;
    if (error != null) throw error;
    return CoachExplanation(_textFor(request));
  }

  static String _textFor(CoachRequest request) {
    final facts = ChessFacts.compute(request);
    final side = request.mover == Side.white ? 'White' : 'Black';
    final played = facts.played;
    final b = StringBuffer();

    if (facts.playedIsBest) {
      b.write(
        '${played.san} is the best move here: it ${CoachPromptBuilder.describeMove(played)}.',
      );
    } else {
      b.write(
        '$side played ${played.san}, which ${CoachPromptBuilder.describeMove(played)}.',
      );
      final best = facts.best;
      if (best != null) {
        b.write(
          ' The engine preferred ${best.san}, which ${CoachPromptBuilder.describeMove(best)}.',
        );
      }
    }
    if (facts.bestForcesMateIn != null) {
      b.write(
        ' That leads to a forced checkmate in ${facts.bestForcesMateIn}.',
      );
    }
    if (facts.playedAllowsMateIn != null) {
      b.write(
        ' The move played allows a forced checkmate in '
        '${facts.playedAllowsMateIn}.',
      );
    }
    return b.toString();
  }
}
