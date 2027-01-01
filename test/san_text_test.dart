import 'package:knight_buddy/widgets/piece_style.dart';
import 'package:knight_buddy/widgets/san_text.dart';
import 'package:dartchess/dartchess.dart' show PieceKind, Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/plain_text.dart';

List<String> pieces(String s) => [
  for (final t in tokenizeSan(s))
    if (t.piece != null) '${t.piece}|${t.rest}',
];

void main() {
  group('tokenizer', () {
    test('finds moves that name a piece', () {
      expect(pieces('Nd3'), ['N|d3']);
      expect(pieces('Bxe5'), ['B|xe5']);
      expect(pieces('Qh5+ and then Kf1'), ['Q|h5+', 'K|f1']);
      expect(pieces('Nbd7'), ['N|bd7']);
      expect(pieces('R1e2'), ['R|1e2']);
      expect(pieces('Qh4xe1#'), ['Q|h4xe1#']);
      expect(pieces('Rxa8#'), ['R|xa8#']);
    });

    test('works inside a sentence and next to punctuation', () {
      expect(pieces('Nf3 develops the knight.'), ['N|f3']);
      expect(pieces('Best was Nf3, not Bc4!'), ['N|f3', 'B|c4']);
      expect(pieces('(Nd3?) is a mistake'), ['N|d3']);
      expect(pieces('After Bxe5, Black loses a piece'), ['B|xe5']);
    });

    test('ordinary words never match', () {
      for (final s in [
        'Be careful',
        'Nobody saw it',
        'Bad idea',
        'Qualify',
        'Kind of',
        'Rest here',
        'Knight takes',
        'Queen on d3',
        'Re',
        'Bd',
        'N1',
        'B7 is a square',
      ]) {
        expect(pieces(s), isEmpty, reason: s);
      }
    });

    test('pawn moves and castling stay plain', () {
      expect(pieces('e4 then exd5 and O-O'), isEmpty);
      expect(tokenizeSan('e4 and O-O').single.hasIcon, isFalse);
    });

    test('a promotion gets the piece after the equals sign', () {
      final t = tokenizeSan('e8=Q+').single;
      expect((t.text, t.promotion, t.rest), ('e8=', 'Q', '+'));
      final capture = tokenizeSan('then exd8=N').firstWhere((t) => t.hasIcon);
      expect((capture.text, capture.promotion), ('exd8=', 'N'));
    });

    test('the text between moves is kept, nothing is lost', () {
      const s = 'Best was Nf3, not Bc4! Then e8=Q+ wins.';
      // Piece moves keep the whole move as their text; a promotion keeps the
      // part before its piece, the piece and what follows it.
      final back = tokenizeSan(s)
          .map(
            (t) => t.promotion == null
                ? t.text
                : '${t.text}${t.promotion}${t.rest}',
          )
          .join();
      expect(back, s);
    });

    test('with plain moves a line of moves is counted move by move', () {
      final moves = [
        for (final t in tokenizeSan(
          '1. e4 e5 2. Nf3 Nc6 3. O-O',
          alsoPlainMoves: true,
        ))
          if (t.isMove) t.text,
      ];
      expect(moves, ['e4', 'e5', 'Nf3', 'Nc6', 'O-O']);
    });
  });

  Widget host(Widget child, {double width = 300}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );

  group('SanText', () {
    testWidgets('a move shows the piece icon and the rest of the move', (
      t,
    ) async {
      await t.pumpWidget(
        host(const SanText('Nf3 develops the knight', textKey: Key('x'))),
      );
      expect(find.byKey(const Key('san-icon-N')), findsOneWidget);
      expect(find.byKey(const Key('san-icon-B')), findsNothing);
      expect(findPlain('Nf3 develops the knight'), findsOneWidget);
    });

    testWidgets('plain text has no icons and is a plain Text', (t) async {
      await t.pumpWidget(host(const SanText('Be careful with Nobody')));
      expect(find.byType(Image), findsNothing);
      expect(t.widget<Text>(find.byType(Text)).data, 'Be careful with Nobody');
    });

    testWidgets('both colours, and the sides alternate in a line', (t) async {
      await t.pumpWidget(host(const SanText('Bxe5', mover: Side.black)));
      final black = t.widget<Image>(find.byKey(const Key('san-icon-B')));
      await t.pumpWidget(host(const SanText('Bxe5')));
      final white = t.widget<Image>(find.byKey(const Key('san-icon-B')));
      expect(black.image, isNot(white.image));

      await t.pumpWidget(
        host(const SanText.alternating('1. e4 Nc6 2. Nf3 Bb4')),
      );
      final knights = t
          .widgetList<Image>(find.byKey(const Key('san-icon-N')))
          .toList();
      expect(knights, hasLength(2));
      // Nc6 is Black's and Nf3 White's: two different pieces.
      expect(knights[0].image, isNot(knights[1].image));
    });

    testWidgets("the answer to a move shows the other side's piece", (t) async {
      List<ImageProvider> icons(String letter) => [
        for (final i in t.widgetList<Image>(
          find.byKey(Key('san-icon-$letter')),
        ))
          i.image,
      ];
      final set = pieceSetNotifier.value.assets;
      for (final text in [
        'After Nc5, Bxd5 wins a piece. Nb6 avoids that.',
        'After d6, Bg5 wins a piece. Nh6 avoids that.',
        'It was equal. After Nc5, Bxd5 wins a piece.',
        'This allows Bxd5, which takes your pawn. A better move was Nb6.',
        'This lets you play Bxd5, taking a pawn. A better move was Nb6.',
        'This lets your opponent play Bxd5. A better move was Nb6.',
      ]) {
        await t.pumpWidget(MaterialApp(home: SanText(text, mover: Side.black)));
        expect(icons('B'), [set[PieceKind.whiteBishop]], reason: text);
        expect(icons('N').toSet(), {set[PieceKind.blackKnight]}, reason: text);
      }
      // Not an answer: both are the same side's.
      await t.pumpWidget(
        const MaterialApp(
          home: SanText(
            'You were winning, and after Bc5 you are losing.',
            mover: Side.black,
          ),
        ),
      );
      expect(icons('B'), [set[PieceKind.blackBishop]]);
    });

    testWidgets('a piece as dark or light as its background is outlined', (
      t,
    ) async {
      for (final (side, pictures) in [(Side.white, 2), (Side.black, 1)]) {
        await t.pumpWidget(host(SanText('Nf3', mover: side)));
        expect(find.byType(Image), findsNWidgets(pictures), reason: '$side');
      }
    });

    testWidgets('the icon and its square never split across lines', (t) async {
      // Narrow enough that the sentence has to wrap many times.
      await t.pumpWidget(
        host(
          const SanText(
            'Best was Nf3 here and Bxe5 there and Qh5+ for the win',
            style: TextStyle(fontSize: 14),
          ),
          width: 90,
        ),
      );
      expect(tester(t), isNull);
      for (final n in ['N', 'B', 'Q']) {
        final icon = t.getRect(find.byKey(Key('san-icon-$n')));
        // The square text sits right of its icon, on the same line.
        final unit = find.ancestor(
          of: find.byKey(Key('san-icon-$n')),
          matching: find.byType(Row),
        );
        final row = t.getRect(unit.first);
        expect(row.contains(icon.center), isTrue);
        expect(row.height, lessThan(30));
      }
    });

    testWidgets('a full stop after a move never starts a line', (t) async {
      await t.pumpWidget(
        host(const SanText('The pick was Qxg7. Then e8=Q, or (Nf3) wins.')),
      );
      // It is in the same unit as the move.
      for (final part in ['xg7.', ',', 'f3)']) {
        expect(find.text(part), findsOneWidget);
      }
      final text = t.widget<RichText>(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().contains('pick'),
        ),
      );
      expect(
        text.text.toPlainText(),
        'The pick was \uFFFC Then \uFFFC or (\uFFFC wins.',
      );
    });

    testWidgets('a move at the end keeps to the number of lines', (t) async {
      for (final text in ['Good is Nf3, and Qxg7.', 'Good is Nf3 and Qxg7']) {
        for (var width = 60.0; width < 200; width += 5) {
          await t.pumpWidget(
            host(
              SanText(
                text,
                textKey: const Key('k'),
                maxLines: 2,
                style: const TextStyle(fontSize: 12, height: 1.3),
              ),
              width: width,
            ),
          );
          expect(
            t.getSize(find.byKey(const Key('k'))).height,
            lessThanOrEqualTo(32),
            reason: '$text at $width',
          );
        }
      }
    });

    testWidgets('no overflow in a narrow bubble with a long line', (t) async {
      await t.pumpWidget(
        host(
          const SanText(
            'Qxf7+ Kd8 Qf8+ Re8 Qxe8+ Kxe8 Nxe5',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          width: 140,
        ),
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('the notation is the semantics label', (t) async {
      await t.pumpWidget(host(const SanText('Nd3 wins', textKey: Key('k'))));
      expect(plainOf(t.widget<Text>(find.byKey(const Key('k')))), 'Nd3 wins');
    });
  });

  testWidgets('the move the coach says it can play has its own color', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: SanText(
          'Good. Now I can play Bc4: it attacks your pawn.',
          mover: Side.white,
        ),
      ),
    );
    final icon = t.widget<Image>(
      find.descendant(
        of: find.byKey(const Key('san-icon-B')),
        matching: find.byType(Image),
        matchRoot: true,
      ),
    );
    expect('${icon.image}', contains('bB'));
  });
}

Object? tester(WidgetTester t) => t.takeException();
