import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/engine/score.dart';
import 'package:dartchess/dartchess.dart';

const bg4Fen = 'r2k1b1r/pp1b1ppp/7n/8/2qn4/N6N/PP1P2PP/R1BKR3 b - - 3 14';

/// Black played Bxa3 where Bg4+ forces mate in 2.
CoachRequest bxa3Request({
  String playedUci = 'f8a3',
  String playedSan = 'Bxa3',
  MoveQuality quality = MoveQuality.inaccuracy,
  bool isMiss = false,
  double winLoss = 0.12,
  int? playerRating,
  String fen = bg4Fen,
}) => CoachRequest(
  ply: 28,
  mover: Side.black,
  moveLabel: '14... $playedSan',
  playedSan: playedSan,
  playedUci: playedUci,
  quality: quality,
  isMiss: isMiss,
  winLoss: winLoss,
  bestWinChance: 1.0,
  playedWinChance: 1.0 - winLoss,
  fenBefore: fen,
  fenAfter: fen,
  scoreBefore: const Score.mate(-2),
  scoreAfter: const Score.mate(-3),
  bestMoveUci: 'd7g4',
  bestMoveSan: 'Bg4+',
  bestLineSan: const ['Bg4+', 'Re2', 'Qxe2#'],
  bestLineText: '14... Bg4+ 15. Re2 Qxe2#',
  playedLineText: '14... Bxa3 15. bxa3',
  playerRating: playerRating,
);
