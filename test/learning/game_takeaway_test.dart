import 'package:dartchess/dartchess.dart' show Chess, Setup, Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/game_takeaway.dart';
import 'package:knight_buddy/learning/mistake_tag.dart';

FlaggedMove slip(
  int ply,
  double loss, {
  required String fen,
  required String played,
  String best = '',
  String reply = '',
  int? cp,
  int? mateIn,
  List<MistakeTag> tags = const [MistakeTag.other],
  MoveQuality quality = MoveQuality.blunder,
  GamePhase phase = GamePhase.middlegame,
}) => FlaggedMove(
  gameId: 'g',
  ply: ply,
  fenBefore: fen,
  playedUci: played,
  bestUci: best.isEmpty ? null : best.split(' ').first,
  pv: best.isEmpty ? const [] : best.split(' '),
  replyPv: reply.isEmpty ? const [] : reply.split(' '),
  evalBeforeCp: cp,
  mateIn: mateIn,
  evalLossCp: 900,
  winLoss: loss,
  quality: quality,
  isMiss: false,
  tags: tags,
  phase: phase,
  color: Chess.fromSetup(Setup.parseFen(fen)).turn,
  timestamp: 0,
);

GameTakeaway takeaway(
  List<FlaggedMove> moves, {
  int userMoves = 30,
  List<FlaggedMove> missedMates = const [],
}) => GameTakeaway.of(
  GameProfile(
    id: 'g',
    color: Side.white,
    playedAt: 0,
    userMoves: userMoves,
    flagged: moves,
    missedMates: missedMates,
  ),
);

/// The knight on e4 is taken by the pawn.
FlaggedMove hangsKnight(int ply, double loss, {String king = 'a1b1'}) => slip(
  ply,
  loss,
  fen: '4k3/8/8/3p4/4N3/8/3P4/K7 w - - 0 1',
  played: king,
  best: 'e4c3',
  reply: 'd5e4',
);

/// Bc5 leaves the bishop to the knight on a4.
FlaggedMove hangsBishop(int ply, double loss) => slip(
  ply,
  loss,
  fen: 'r2qkb1r/pppb1ppp/2n2n2/1B6/N1Pp4/8/PP1P1PPP/RNBQ1RK1 b kq - 1 8',
  played: 'f8c5',
  best: 'a7a6 b5c6 d7c6 b2b3 f8e7 f1e1 e8g8',
  reply: 'a4c5 c6e5 d1e2 e8g8 e2e5 c7c6',
  cp: 172,
);

/// Nothing on the board explains it.
FlaggedMove quiet(
  int ply,
  double loss, {
  int? cp,
  GamePhase phase = GamePhase.middlegame,
}) => slip(
  ply,
  loss,
  cp: cp,
  phase: phase,
  fen: '4k3/8/8/8/8/8/3P4/K7 w - - 0 1',
  played: 'a1b1',
  best: 'd2d4',
  reply: 'e8d7',
);

/// White has Ra8 mate.
FlaggedMove letsMateGo(int ply, {MoveQuality quality = MoveQuality.good}) =>
    slip(
      ply,
      0,
      fen: '6k1/5ppp/8/8/8/8/5PPP/R2Q2K1 w - - 0 1',
      played: 'h2h3',
      best: 'a1a8',
      mateIn: 1,
      tags: const [MistakeTag.missedMate],
      quality: quality,
    );

void main() {
  test('the kind of mistake that cost the most is the lesson', () {
    final t = takeaway([
      hangsBishop(9, 0.3),
      hangsKnight(21, 0.25),
      quiet(31, 0.35),
    ]);
    expect(t.lesson, Lesson.protect);
    expect(t.times, 2);
    expect(t.mistakes, 3);
    expect(t.costliest!.ply, 31);
    // The move shown is one the lesson is about.
    expect(t.example!.ply, 9);
    expect(
      t.text,
      'Twice, your move let your opponent win something, such as a piece on '
      'move 8. Before each move, check what your opponent could take or attack after it.',
    );
  });

  test('a small slip does not explain a game decided by another move', () {
    final t = takeaway([hangsKnight(9, 0.1), quiet(21, 0.6)]);
    expect(t.lesson, isNull);
    expect(t.costliest!.ply, 21);
    expect(t.title, 'One move to remember');
  });

  test('the same piece left there move after move counts once', () {
    final t = takeaway([
      hangsKnight(9, 0.2),
      hangsKnight(11, 0.2, king: 'a1a2'),
    ]);
    expect(t.times, 1);
    expect(t.text, startsWith('Once, '));
    // Much later it is another piece.
    expect(takeaway([hangsKnight(9, 0.2), hangsKnight(31, 0.2)]).times, 2);
  });

  test('winning the same piece another way is not a missed chance', () {
    // gxf3 takes the knight, just like the better Qxf3.
    final gxf3 = slip(
      15,
      0.2,
      fen: 'r1bqkbnr/p4ppp/2p5/4p3/B7/2N2n2/PPPP1PPP/R1BQK2R w KQkq - 0 8',
      played: 'g2f3',
      best: 'd1f3 c8d7 e1g1 d8f6 f3e3 g8h6 d2d4',
      reply: 'd8c7 d1e2 c8e6 a4b3 e6b3 a2b3 f8d6',
      cp: 304,
    );
    expect(gxf3.reason!.wins, isNull);
    expect(Lesson.of(gxf3), isNull);
  });

  test('losing the queen is about the queen, not the pawn passed up', () {
    // Bb5 allows Nf3+ and Qxd4; Qxd5 would have won a pawn.
    final bb5 = slip(
      25,
      0.6,
      fen: 'r4rk1/ppp2ppp/3b1q2/3pnP2/3Q4/P1NB4/1PP2PPP/R1B2RK1 w - - 3 13',
      played: 'd3b5',
      best: 'd4d5 a8d8 d3e2 f8e8 d5e4 g7g6 g2g3',
      reply: 'e5f3 g2f3 f6d4 c3e2 d4f6 e2g3 c7c6',
      cp: 471,
    );
    expect(bb5.reason!.wins, isNotNull);
    expect(Lesson.of(bb5), Lesson.protect);
  });

  test('an even trade is not a loss, whatever its pattern says', () {
    // h6 Bxc7 hxg5 trades the queens.
    final h6 = slip(
      32,
      0.2,
      fen: 'r1b2rk1/ppq3pp/4pn2/2p3Q1/2PpPB2/3P4/PP4PP/R1N1KB1R b KQ - 4 16',
      played: 'h7h6',
      best: 'c7b6 c1b3 e6e5 f4d2 f6g4 f1e2 h7h6',
      reply: 'f4c7 h6g5 c7d6 f8f7 f1e2 f6d7 e4e5',
      cp: -316,
      tags: const [MistakeTag.blunderedQueen],
    );
    expect(Lesson.of(h6), isNull);
  });

  test('a piece that could be won is a chance missed', () {
    // d3 passes up Nxc5.
    final d3 = slip(
      17,
      0.3,
      fen: 'r2qk2r/pppb1ppp/2n2n2/1Bb5/N1Pp4/8/PP1P1PPP/RNBQ1RK1 w kq - 2 9',
      played: 'd2d3',
      best: 'a4c5 c6e5 d1e2 e8g8 e2e5 c7c6',
      reply: 'c5e7 b1d2 a7a6 b5c6 d7c6 f1e1 e8g8',
      cp: 478,
    );
    expect(Lesson.of(d3), Lesson.capture);
  });

  test('a checkmate is a lesson only when it is near', () {
    final near = slip(
      9,
      0.5,
      fen: '6k1/8/8/8/8/8/r4PPP/3R2K1 w - - 0 1',
      played: 'd1b1',
      best: 'h2h3',
      reply: 'a2a1 g2g3 a1b1',
      tags: const [MistakeTag.allowedMate],
    );
    expect(Lesson.of(near), isNot(Lesson.allowedMate));
    final mated = slip(
      9,
      0.5,
      fen: '6k1/8/8/8/8/8/r4PPP/3R2K1 w - - 0 1',
      played: 'd1d3',
      best: 'h2h3',
      reply: 'a2a1 d3d1 a1d1',
      tags: const [MistakeTag.allowedMate],
    );
    expect(Lesson.of(mated), Lesson.allowedMate);
    expect(
      Lesson.of(
        slip(
          9,
          0.5,
          fen: '4k3/8/8/8/8/8/3P4/K7 w - - 0 1',
          played: 'a1b1',
          mateIn: 8,
          tags: const [MistakeTag.missedMate],
        ),
      ),
      isNull,
    );
  });

  test('a checkmate let go in a won game is still worth a look', () {
    final t = takeaway(const [], missedMates: [letsMateGo(41)]);
    expect(t.mistakes, 0);
    expect(t.lesson, Lesson.missedMate);
    expect(t.costliest!.ply, 41);
  });

  test('no mistakes', () {
    expect(takeaway(const []).title, 'Well played!');
    final short = takeaway(const [], userMoves: 2);
    expect(short.tooShort, isTrue);
    expect(short.title, 'A very short game');
    final inaccuracy = slip(
      9,
      0.06,
      fen: '4k3/8/8/3p4/4N3/8/3P4/K7 w - - 0 1',
      played: 'a1b1',
      reply: 'd5e4',
      quality: MoveQuality.inaccuracy,
    );
    expect(takeaway([inaccuracy]).title, 'Well played!');
  });

  test('without a pattern it says when in the game the mistakes came', () {
    final t = takeaway([
      quiet(9, 0.3, phase: GamePhase.opening),
      quiet(31, 0.2),
      quiet(35, 0.25),
      quiet(41, 0.2),
    ]);
    expect(t.lesson, isNull);
    expect(t.title, 'Slow down in the middlegame');
    expect(t.text, startsWith('3 of your 4 mistakes came in the middlegame.'));
    expect(t.example!.ply, 35);
    // Spread over the game, that says nothing.
    final spread = takeaway([
      quiet(9, 0.3, phase: GamePhase.opening),
      quiet(31, 0.2),
      quiet(71, 0.25, phase: GamePhase.endgame),
    ]);
    expect(spread.title, 'One move to remember');
    expect(spread.text, startsWith('Move 1 cost you more than any other.'));
  });

  test('a lead that was given back is its own advice', () {
    final t = takeaway([quiet(31, 0.4, cp: 700)]);
    expect(t.title, 'Careful when you are ahead');
    expect(t.text, startsWith('You were ahead, and move 1 gave much of it'));
  });

  test('every pattern with a habit has one, and "other" has none', () {
    expect(Lesson.against(MistakeTag.hangingPiece), Lesson.protect);
    expect(Lesson.against(MistakeTag.missedMate), Lesson.missedMate);
    expect(Lesson.against(MistakeTag.kingSafety), Lesson.castle);
    expect(Lesson.against(MistakeTag.other), isNull);
  });

  test('a queen that attacks the king and a rook is a double attack', () {
    final t = takeaway([
      slip(
        4,
        0.4,
        fen: 'rnbqkbnr/pppp1ppp/8/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR b KQkq - 1 2',
        played: 'g7g6',
        best: 'b8c6 f1c4 g7g6 h5f3 g8f6 g1e2 f8g7',
        reply: 'h5e5 d8e7 e5h8 b8c6 b1c3 g8f6 d2d3',
        cp: -24,
        phase: GamePhase.opening,
      ),
    ]);
    expect(t.lesson, Lesson.allowedFork);
  });
}
