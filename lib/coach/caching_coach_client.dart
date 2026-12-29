import 'coach_client.dart';
import 'coach_request.dart';

/// Remembers explanations in memory so the same move is never requested twice.
///
/// Identical requests made at the same time share one call. Failures are not
/// remembered, so a retry asks again.
class CachingCoachClient implements CoachClient {
  CachingCoachClient(this._inner);

  final CoachClient _inner;
  final Map<String, CoachExplanation> _done = {};
  final Map<String, Future<CoachExplanation>> _inFlight = {};

  int get size => _done.length;

  void clear() => _done.clear();

  /// The same move in the same position with the same best move and player
  /// rating gets the same explanation. Only the first four FEN fields count,
  /// so reaching a position by another move order still hits the cache.
  static String keyFor(CoachRequest request) {
    final fen = request.fenBefore.split(' ').take(4).join(' ');
    return '$fen|${request.playedUci}|${request.bestMoveUci}|'
        '${request.playerRating}';
  }

  @override
  Future<CoachExplanation> explain(CoachRequest request) {
    final key = keyFor(request);
    final cached = _done[key];
    if (cached != null) return Future.value(cached.asCached());

    final running = _inFlight[key];
    if (running != null) return running;

    final future = _inner
        .explain(request)
        .then((explanation) {
          _done[key] = explanation;
          return explanation;
        })
        .whenComplete(() {
          // A block body on purpose: returning the removed future would make
          // whenComplete wait on the very future it belongs to.
          _inFlight.remove(key);
        });
    _inFlight[key] = future;
    return future;
  }
}
