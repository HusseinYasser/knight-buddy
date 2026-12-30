import 'package:dartchess/dartchess.dart';

/// Static checks on captures, used to tell a real sacrifice from a trade, and
/// a hard-to-find move from simply taking something. They play the legal
/// captures out on the board, so pins and checks are respected; no engine.

int _value(Role role) => switch (role) {
  Role.pawn => 1,
  Role.knight || Role.bishop => 3,
  Role.rook => 5,
  Role.queen => 9,
  Role.king => 100,
};

/// A minor piece: the least that counts as "a piece".
const _minor = 3;

/// The legal captures in [pos] (en passant left out: it only takes a pawn),
/// optionally only those landing on [on].
Iterable<NormalMove> _captures(Position pos, {Square? on}) sync* {
  final theirs = pos.board.bySide(pos.turn.opposite);
  for (final entry in pos.legalMoves.entries) {
    for (final to in entry.value.squares) {
      if (!theirs.has(to) || (on != null && to != on)) continue;
      final promotes =
          pos.board.roleAt(entry.key) == Role.pawn &&
          (to.rank == Rank.first || to.rank == Rank.eighth);
      yield NormalMove(
        from: entry.key,
        to: to,
        promotion: promotes ? Role.queen : null,
      );
    }
  }
}

/// What the side to move wins by capturing on [square], when both sides keep
/// taking there with their cheapest piece and stop when it no longer pays.
int _exchange(Position pos, Square square) {
  final target = pos.board.roleAt(square);
  if (target == null) return 0;
  NormalMove? cheapest;
  for (final m in _captures(pos, on: square)) {
    if (cheapest == null ||
        _value(pos.board.roleAt(m.from)!) <
            _value(pos.board.roleAt(cheapest.from)!)) {
      cheapest = m;
    }
  }
  if (cheapest == null) return 0;
  final gain = _value(target) - _exchange(pos.playUnchecked(cheapest), square);
  return gain > 0 ? gain : 0;
}

/// The most the side to move can win with one capture and the exchange that
/// follows it.
int _bestCapture(Position pos) {
  var best = 0;
  for (final square in {for (final m in _captures(pos)) m.to}) {
    final gain = _exchange(pos, square);
    if (gain > best) best = gain;
  }
  return best;
}

/// The most the side to move in [pos] can win by taking something now: zero
/// when nothing hangs.
int bestCaptureGain(Position pos) => _bestCapture(pos);

/// The points [move] wins on the spot: what it takes, less what it loses to
/// the captures that follow on that square. Zero for a move that takes
/// nothing.
int captureGain(Position before, Move move) {
  if (move is! NormalMove) return 0;
  final target = before.board.pieceAt(move.to);
  if (target == null || target.color == before.turn) return 0;
  return _value(target.role) - _exchange(before.playUnchecked(move), move.to);
}

/// A piece the opponent may take for free, or nearly.
typedef Offer = ({Square square, Role role});

/// The most valuable real offer in [pos], where the opponent of the side that
/// just moved is to play: a piece they can take such that the owner's best
/// capture afterwards leaves the owner at least a minor piece down. Pawns are
/// small change here: winning one does not make up for a piece. With [on], only
/// the piece on that square.
Offer? _offerIn(Position pos, {int alreadyWon = 0, Square? on}) {
  Offer? best;
  var bestNet = 0;
  for (final m in _captures(pos, on: on)) {
    final role = pos.board.roleAt(m.to)!;
    if (_value(role) < _minor) continue;
    final after = pos.playUnchecked(m);
    final back = _bestCapture(after);
    final net = _value(role) - (back > 1 ? back : 0) - alreadyWon;
    if (net >= _minor && net > bestNet) {
      bestNet = net;
      best = (square: m.to, role: role);
    }
  }
  return best;
}

/// The piece [move] sacrifices, or null when it does not. Not a sacrifice:
///
/// * a trade, or a pawn;
/// * a rook for a minor piece (less than a piece is given up);
/// * a piece that was lost anyway (no legal move would have saved it);
/// * a piece that already stood on offer the last time the opponent could
///   take ([previous] is the position then): that was the sacrifice, not this.
Offer? sacrificeOf(Position before, Move move, {Position? previous}) {
  if (move is! NormalMove) return null;
  Offer? offerAfter(NormalMove m) {
    final taken = before.board.pieceAt(m.to);
    final won = taken == null || taken.color == before.turn
        ? 0
        : _value(taken.role);
    return _offerIn(before.playUnchecked(m), alreadyWon: won > 1 ? won : 0);
  }

  final offer = offerAfter(move);
  if (offer == null) return null;

  if (offer.square != move.to && previous != null) {
    if (_offerIn(previous, on: offer.square)?.role == offer.role) return null;
  }

  // Could it have been avoided? Some other move must leave nothing on offer.
  for (final entry in before.legalMoves.entries) {
    final isPawn = before.board.roleAt(entry.key) == Role.pawn;
    for (final to in entry.value.squares) {
      final promotes =
          isPawn && (to.rank == Rank.first || to.rank == Rank.eighth);
      final other = NormalMove(
        from: entry.key,
        to: to,
        promotion: promotes ? Role.queen : null,
      );
      if (other.from == move.from && other.to == move.to) continue;
      if (offerAfter(other) == null) return offer;
    }
  }
  return null;
}
