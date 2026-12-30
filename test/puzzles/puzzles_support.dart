import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/theme.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const backRankFen = '6k1/5ppp/8/8/8/8/5PPP/R5K1 w - - 0 1';
const ladderFen = '7k/8/8/8/8/8/R7/1R4K1 w - - 0 1';

Puzzle backRank({
  String id = 'g#21',
  String? pgn,
  int? ply = 21,
  String? opponent = 'bob',
}) => Puzzle(
  id: id,
  fen: backRankFen,
  solution: const ['a1a8'],
  source: PuzzleSource.own,
  mateIn: 1,
  gameId: 'g',
  ply: ply,
  opponent: opponent,
  pgn: pgn,
  playedUci: 'g1f1',
  isMiss: true,
);

Puzzle ladder({String id = 'g#31'}) => Puzzle(
  id: id,
  fen: ladderFen,
  solution: const ['b1b7', 'h8g8', 'a2a8'],
  source: PuzzleSource.own,
  mateIn: 2,
  gameId: 'g',
  ply: 31,
  opponent: 'bob',
  playedUci: 'g1f1',
);

/// Gives the same [answer] to every move.
class FakeJudge implements PuzzleJudge {
  FakeJudge({this.answer = JudgeAnswer.good});

  JudgeAnswer answer;
  int asked = 0;

  @override
  Future<JudgeAnswer> judge(Puzzle puzzle, Position before, Move played) async {
    asked++;
    return answer;
  }

  @override
  Future<void> dispose() async {}
}

AppSession puzzleSession({
  PuzzleProgressStore? puzzles,
  ProfileStore? profile,
}) {
  SharedPreferences.setMockInitialValues({});
  return AppSession(
    profile: profile ?? ProfileStore(storage: MemoryProfileStorage()),
    puzzles:
        puzzles ?? PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
  );
}

Widget host(AppSession session, Widget home) => SessionScope(
  session: session,
  child: MaterialApp(
    theme: knightBuddyTheme(),
    debugShowCheckedModeBanner: false,
    home: home,
  ),
);

/// Plays [uci] on the puzzle board with two taps (select, then destination).
Future<void> tapMove(
  WidgetTester t,
  String uci, {
  Side orientation = Side.white,
}) async {
  final board = find.byKey(const Key('puzzle-board'));
  final top = t.getTopLeft(board);
  final square = t.getSize(board).width / 8;
  Offset centre(String s) {
    final file = s.codeUnitAt(0) - 'a'.codeUnitAt(0);
    final rank = int.parse(s[1]) - 1;
    final x = orientation == Side.white ? file : 7 - file;
    final y = orientation == Side.white ? 7 - rank : rank;
    return top + Offset((x + 0.5) * square, (y + 0.5) * square);
  }

  await t.tapAt(centre(uci.substring(0, 2)));
  await t.pump();
  await t.tapAt(centre(uci.substring(2, 4)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

void phone(WidgetTester t, [Size size = const Size(390, 844)]) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}
