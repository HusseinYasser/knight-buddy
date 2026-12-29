import 'package:dartchess/dartchess.dart';

import '../engine/fake_engine.dart';

/// "position after these moves" (SAN) as the FEN the app would use.
String fenAfter(String sans) {
  Position pos = Chess.initial;
  for (final s in sans.split(' ').where((s) => s.isNotEmpty)) {
    pos = pos.play(pos.parseSan(s)!);
  }
  return pos.fen;
}

/// An engine that knows every legal move. [script] gives, for a position (the
/// placement and the side to move of its FEN), the move it prefers and its
/// score for the side to move; anywhere else it likes the first legal move
/// and calls the game level. All other moves are 9 pawns worse.
FakeEngine scriptedEngine(Map<String, (String, int)> script) {
  final byKey = {for (final e in script.entries) keyOf(e.key): e.value};
  return FakeEngine(
    onGo: (fen) {
      final pos = Chess.fromSetup(Setup.parseFen(fen));
      final moves = [
        for (final e in pos.legalMoves.entries)
          for (final to in e.value.squares)
            NormalMove(
              from: e.key,
              to: to,
              promotion:
                  pos.board.roleAt(e.key) == Role.pawn &&
                      (to.rank == Rank.first || to.rank == Rank.eighth)
                  ? Role.queen
                  : null,
            ).uci,
      ];
      final (best, cp) = byKey[keyOf(fen)] ?? (moves.first, 0);
      moves
        ..remove(best)
        ..insert(0, best);
      return [
        for (var i = 0; i < moves.length; i++)
          'info depth 14 multipv ${i + 1} score cp ${i == 0 ? cp : cp - 900} '
              'pv ${moves[i]}',
        'bestmove $best',
      ];
    },
  );
}

String keyOf(String fen) => fen.split(' ').take(2).join(' ');

/// 1. Nc3 d5 2. a3 d4 attacks the knight on c3. Ignoring it (3. a4) costs the knight.
final knightAttacked = fenAfter('Nc3 d5 a3 d4');
final knightScript = <String, (String, int)>{
  fenAfter('Nc3'): ('d7d5', 0),
  fenAfter('Nc3 d5 a3'): ('d5d4', 0),
  knightAttacked: ('c3b1', 0),
  fenAfter('Nc3 d5 a3 d4 a4'): ('d4c3', 500),
};

/// 1. f3 e5 2. g4 Qh4# with the user as Black.
final foolsMate = <String, (String, int)>{
  kInitialFEN: ('f2f3', 0),
  fenAfter('f3 e5'): ('g2g4', 0),
};
