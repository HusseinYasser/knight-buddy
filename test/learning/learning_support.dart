import 'dart:convert';

import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/learning/game_index.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/models/chesscom_game.dart' show GameOutcome;
import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../coach/real_game_fixture.dart';
import '../engine/fake_engine.dart';

/// A scripted engine that gives exactly the verdicts of the real analysed
/// game (see real_game_fixture.dart), position by position.
FakeEngine realGameEngine({Future<void> Function()? beforeGo}) {
  final byFen = {for (final e in realGameEvals()) e!.fen: e};
  return FakeEngine(
    beforeGo: beforeGo,
    onGo: (fen) {
      final PositionEval e = byFen[fen]!;
      final white = fen.split(' ')[1] == 'w';
      final score = e.lines.first.score;
      // UCI scores are from the side to move's point of view.
      final text = score.mate != null
          ? 'mate ${white ? score.mate : -score.mate!}'
          : 'cp ${white ? score.cp : -score.cp!}';
      return [
        'info depth 14 multipv 1 score $text pv ${e.lines.first.pv.join(' ')}',
        'bestmove ${e.bestMove}',
      ];
    },
  );
}

/// chess.com for the user `testuser`, who has just played the real game as
/// Black (and, if [two], an identical copy of it a day earlier).
MockClient fakeTestUserChessCom({
  bool fail = false,
  bool two = false,
}) => MockClient((req) async {
  if (fail) return http.Response('oops', 500);
  http.Response ok(Object body) => http.Response(json.encode(body), 200);
  Map<String, Object?> game(int endTime, String link) => {
    'url': link,
    // The user's chess.com name here is `testuser`.
    'pgn':
        '[Link "$link"] ${realGamePgn.replaceAll('TestPlayerTwo', 'testuser')}',
    'time_class': 'blitz',
    'time_control': '300',
    'end_time': endTime,
    'rated': true,
    'rules': 'chess',
    'white': {
      'username': 'testopponent',
      'rating': 500,
      'result': 'checkmated',
    },
    'black': {'username': 'testuser', 'rating': 480, 'result': 'win'},
  };
  if (req.url.path == '/pub/player/testuser/games/archives') {
    return ok({
      'archives': ['https://api.chess.com/pub/player/testuser/games/2026/12'],
    });
  }
  if (req.url.path == '/pub/player/testuser/games/2026/12') {
    return ok({
      'games': [
        game(1765900000, 'https://www.chess.com/game/live/2'),
        if (two) game(1765800000, 'https://www.chess.com/game/live/1'),
      ],
    });
  }
  return http.Response('not found', 404);
});

/// A profile with a realistic spread: twelve games over three weeks, mostly
/// hung pieces and early-game slips, fewer mistakes lately.
Future<ProfileStore> populatedStore({DateTime? now, String? user}) async {
  final at = now ?? DateTime.now();
  final store = ProfileStore(storage: MemoryProfileStorage());
  // A profile belongs to one chess.com account: the test's `alice`, unless
  // told otherwise. Connect the same name to see it.
  await store.switchTo(user ?? 'alice');
  const spread = <List<(MistakeTag, GamePhase, MoveQuality)>>[
    [
      (MistakeTag.hangingPiece, GamePhase.middlegame, MoveQuality.blunder),
      (MistakeTag.openingDevelopment, GamePhase.opening, MoveQuality.mistake),
      (MistakeTag.missedCapture, GamePhase.middlegame, MoveQuality.mistake),
    ],
    [
      (MistakeTag.hangingPiece, GamePhase.opening, MoveQuality.blunder),
      (MistakeTag.allowedFork, GamePhase.middlegame, MoveQuality.blunder),
    ],
    [
      (MistakeTag.hangingPiece, GamePhase.middlegame, MoveQuality.mistake),
      (MistakeTag.blunderedQueen, GamePhase.middlegame, MoveQuality.blunder),
      (MistakeTag.openingDevelopment, GamePhase.opening, MoveQuality.mistake),
    ],
    [
      (MistakeTag.missedMate, GamePhase.middlegame, MoveQuality.blunder),
      (MistakeTag.endgameSlip, GamePhase.endgame, MoveQuality.mistake),
    ],
  ];
  for (var i = 0; i < 12; i++) {
    final daysAgo = i < 4 ? i + 1 : 9 + i * 2; // four this week, eight earlier
    final playedAt = at
        .subtract(Duration(days: daysAgo))
        .millisecondsSinceEpoch;
    // Fewer mistakes in the recent games.
    final picks = i < 4 ? spread[i % 4].take(1) : spread[i % 4];
    await store.record(
      GameProfile(
        id: 'game-$i',
        color: Side.black,
        playedAt: playedAt,
        userMoves: 24,
        flagged: [
          for (final (n, (tag, phase, quality)) in picks.indexed)
            FlaggedMove(
              gameId: 'game-$i',
              ply: 8 + n * 10,
              fenBefore:
                  'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
              playedUci: 'a2a3',
              bestUci: 'e2e4',
              evalLossCp: 250,
              winLoss: quality == MoveQuality.blunder ? 0.35 : 0.24,
              quality: quality,
              isMiss: false,
              tags: [tag],
              phase: phase,
              color: Side.black,
              timestamp: playedAt,
            ),
        ],
      ),
      owner: store.bucket,
    );
  }
  return store;
}

/// A profile for the summaries: [fetched] games of [tc] in the index (newest
/// first, a day and a half apart), the newest [analysedCount] of them
/// analysed, with accuracies that wander upwards over time.
Future<ProfileStore> summaryStore({
  String user = 'alice',
  String tc = 'blitz',
  int fetched = 24,
  int analysedCount = 10,
  int book = 0,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final store = ProfileStore(storage: MemoryProfileStorage());
  await store.switchTo(user);
  GameOutcome outcome(int i) => i % 3 == 0
      ? GameOutcome.loss
      : i % 7 == 0
      ? GameOutcome.draw
      : GameOutcome.win;
  int when(int i) =>
      at.subtract(Duration(hours: 36 * i + 2)).millisecondsSinceEpoch;
  Side color(int i) => i.isEven ? Side.white : Side.black;
  await store.recordIndex([
    for (var i = 0; i < fetched; i++)
      GameIndexEntry(
        id: '$tc-$i',
        endTime: when(i),
        timeClass: tc,
        outcome: outcome(i),
        color: color(i),
        opponent: 'opponent$i',
        opponentRating: 1500,
        ownRating: 600 + (fetched - i),
      ),
  ], owner: store.bucket);
  for (var i = 0; i < analysedCount; i++) {
    await store.record(
      GameProfile(
        id: '$tc-$i',
        color: color(i),
        playedAt: when(i),
        userMoves: 31,
        flagged: const [],
        opponent: 'opponent$i',
        timeClass: tc,
        outcome: outcome(i),
        // Older games (large i) a little worse, so the line climbs.
        accuracy: 80.0 - ((i * 7) % 11) - i * 1.2,
        counts: QualityCounts(
          brilliant: 1,
          great: 2,
          best: 9,
          excellent: 6,
          good: 4,
          inaccuracy: 4,
          mistake: 3,
          blunder: 1,
          miss: 1,
          book: book,
        ),
      ),
      owner: store.bucket,
    );
  }
  return store;
}
