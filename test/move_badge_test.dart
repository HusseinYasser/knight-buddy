import 'package:knight_buddy/analysis/move_review.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/board_badge.dart';
import 'package:knight_buddy/widgets/move_badge.dart';
import 'package:knight_buddy/widgets/move_quality_style.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell/shell_support.dart' as shell;

void main() {
  group('where the board badge goes', () {
    const board = 400.0; // squares of 50, a badge of 21

    test('on the top-right corner of the square, from either side', () {
      // e4 for White: the fifth file, the fourth rank up.
      expect(
        badgeRect(Square.e4, Side.white, board).center,
        const Offset(250, 200),
      );
      // The same square from Black's side.
      expect(
        badgeRect(Square.e4, Side.black, board).center,
        const Offset(200, 150),
      );
    });

    test('stays inside the board at every edge and corner', () {
      const whole = Rect.fromLTWH(0, 0, board, board);
      for (final side in Side.values) {
        for (final square in Square.values) {
          final r = badgeRect(square, side, board);
          expect(whole.expandToInclude(r), whole, reason: '$square $side');
        }
      }
      expect(badgeRect(Square.h8, Side.white, board).topRight, whole.topRight);
      expect(badgeRect(Square.a1, Side.black, board).topRight, whole.topRight);
    });

    test('castling puts it on the king\'s new square', () {
      final game = ParsedGame.fromPgn(
        '1. e4 d5 2. Nf3 Nc6 3. Be2 Bf5 4. O-O Qd6 5. d3 O-O-O *',
      );
      expect(landingSquare(game.plies[6]), Square.g1);
      expect(landingSquare(game.plies[9]), Square.c8);
      expect(landingSquare(game.plies[0]), Square.e4);
    });
  });

  testWidgets('no badge without a verdict; touches go through', (t) async {
    final ply = ParsedGame.fromPgn('1. e4 *').plies.first;
    var taps = 0;
    Widget app(MoveMark? mark) => MaterialApp(
      home: Center(
        child: BoardWithBadge(
          size: 400,
          orientation: Side.white,
          mark: mark,
          ply: ply,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.square(dimension: 400),
          ),
        ),
      ),
    );
    await t.pumpWidget(app(null));
    expect(find.byKey(const Key('board-badge')), findsNothing);
    await t.pumpWidget(app(MoveMark.blunder));
    final badge = find.byKey(const Key('board-badge'));
    expect(badge, findsOneWidget);
    await t.tapAt(t.getCenter(badge));
    expect(taps, 1);
  });

  testWidgets('every verdict has a name for screen readers', (t) async {
    final handle = t.ensureSemantics();
    for (final mark in MoveMark.values) {
      await t.pumpWidget(MaterialApp(home: Center(child: MoveBadge(mark))));
      expect(find.bySemanticsLabel(mark.label), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('a picture of every badge at the sizes used', (t) async {
    await shell.useRealFonts(t);
    shell.phone(t, const Size(390, 300));
    await t.pumpWidget(
      shell.shootable(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: knightBuddyTheme(),
          home: Scaffold(
            body: Column(
              children: [
                for (final (size, color) in const [
                  (13.0, Color(0xFF262421)),
                  (15.0, Color(0xFFF1EEE4)),
                  (20.0, Color(0xFF5A9BEF)),
                  (34.0, Color(0xFFFFFFFF)),
                ])
                  Container(
                    color: color,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final m in MoveMark.values)
                          MoveBadge(m, size: size),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    await shell.snapshot(t, 'badges');
  });
}
