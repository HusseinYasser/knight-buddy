import 'package:dartchess/dartchess.dart';

/// Pieces taken off the board and the resulting material balance, worked out
/// from a single position (so it works at any point of the game).
class CapturedPieces {
  const CapturedPieces._(this._capturedBy, this._balance);

  /// Captured pieces per capturing side, sorted pawns first, queens last.
  final Map<Side, List<Role>> _capturedBy;

  /// White's material minus Black's, in pawns.
  final int _balance;

  /// Pieces [side] has captured (i.e. the opponent's missing pieces).
  List<Role> capturedBy(Side side) => _capturedBy[side]!;

  /// How many pawns' worth of material [side] is ahead by; 0 if level or
  /// behind. Based on the pieces still on the board, so promotions count.
  int advantageOf(Side side) {
    final mine = side == Side.white ? _balance : -_balance;
    return mine > 0 ? mine : 0;
  }

  static const _startCounts = {
    Role.pawn: 8,
    Role.knight: 2,
    Role.bishop: 2,
    Role.rook: 2,
    Role.queen: 1,
  };

  static const _values = {
    Role.pawn: 1,
    Role.knight: 3,
    Role.bishop: 3,
    Role.rook: 5,
    Role.queen: 9,
  };

  /// Display order: cheapest first, like chess.com.
  static const _order = [
    Role.pawn,
    Role.knight,
    Role.bishop,
    Role.rook,
    Role.queen,
  ];

  /// Analyses [fen]. Assumes a game from the standard starting position.
  factory CapturedPieces.fromFen(String fen) {
    final board = Setup.parseFen(fen).board;

    final lost = <Side, List<Role>>{};
    final material = <Side, int>{};
    for (final side in Side.values) {
      final counts = board.materialCount(side);

      // A pawn that promoted is missing from the pawn count but was not
      // captured, so don't list it as lost. (Edge case: if the promoted piece
      // was itself captured later, a pawn is shown instead of the piece.
      // The material balance below is still exact.)
      var promotions = 0;
      for (final role in _order.skip(1)) {
        final extra = counts[role]! - _startCounts[role]!;
        if (extra > 0) promotions += extra;
      }

      final missing = <Role>[];
      for (final role in _order) {
        var n = _startCounts[role]! - counts[role]!;
        if (role == Role.pawn) n -= promotions;
        for (var i = 0; i < n; i++) {
          missing.add(role);
        }
      }
      lost[side] = missing;
      material[side] = [
        for (final role in _order) counts[role]! * _values[role]!,
      ].fold(0, (a, b) => a + b);
    }

    return CapturedPieces._(
      // White captured what Black lost, and vice versa.
      {Side.white: lost[Side.black]!, Side.black: lost[Side.white]!},
      material[Side.white]! - material[Side.black]!,
    );
  }
}
