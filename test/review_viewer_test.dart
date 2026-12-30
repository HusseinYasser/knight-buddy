import 'dart:async';

import 'package:knight_buddy/data/sample_pgn.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:chessground/chessground.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/widgets/move_badge.dart';
import 'package:knight_buddy/widgets/next_flag_button.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/fake_engine.dart';
import 'shell/shell_support.dart' as shell;

/// A six-ply game with a scripted engine verdict for every position.
///
/// | idx | position after | White's eval | engine's best |
/// | 0   | start          | +0.30        | e2e4          |
/// | 1   | 1.e4           | +0.30        | e7e5          |
/// | 2   | 1...e5         | +0.30        | g1f3          |
/// | 3   | 2.Nf3          | +0.30        | g8f6          |
/// | 4   | 2...Nc6        | +6.00        | d2d4          |
/// | 5   | 3.Bb5          | +1.00        | a7a6          |
/// | 6   | 3...a6         | +1.00        | b1c3          |
///
/// So: 2...Nc6 is a Black blunder (it was not Nf6, and White jumps to +6),
/// and 3.Bb5 throws that win away (+6 -> +1): a White blunder *and* a miss.
final storyGame = ParsedGame.fromPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 *');

const _whiteCp = [30, 30, 30, 30, 600, 100, 100];
const _best = ['e2e4', 'e7e5', 'g1f3', 'g8f6', 'd2d4', 'a7a6', 'b1c3'];

FakeEngine storyEngine({Future<void> Function()? beforeGo}) {
  final fens = [storyGame.startFen, ...storyGame.plies.map((p) => p.fenAfter)];
  return FakeEngine(
    beforeGo: beforeGo,
    onGo: (fen) {
      final i = fens.indexOf(fen);
      final whiteToMove = fen.split(' ')[1] == 'w';
      // UCI scores are from the side to move's point of view.
      final cp = whiteToMove ? _whiteCp[i] : -_whiteCp[i];
      return [
        'info depth 10 multipv 1 score cp $cp pv ${_best[i]}',
        'bestmove ${_best[i]}',
      ];
    },
  );
}

Widget storyApp({
  Side orientation = Side.white,
  FakeEngine? engine,
  ParsedGame? game,
}) => EngineScope(
  startEngine: () async => engine ?? storyEngine(),
  child: MaterialApp(
    home: GameViewer(game: game ?? storyGame, initialOrientation: orientation),
  ),
);

/// A move in the strip as text: figurine letter, move, then the badge's verdict
/// in brackets.
String strip(WidgetTester t, int ply) {
  final chip = find.byKey(Key('move-$ply'));
  final buffer = StringBuffer();
  for (final letter in ['K', 'Q', 'R', 'B', 'N']) {
    if (find
        .descendant(of: chip, matching: find.byKey(Key('figurine-$letter')))
        .evaluate()
        .isNotEmpty) {
      buffer.write(letter);
    }
  }
  for (final text in t.widgetList<Text>(
    find.descendant(of: chip, matching: find.byType(Text)),
  )) {
    buffer.write(text.data ?? text.textSpan!.toPlainText());
  }
  for (final badge in t.widgetList<MoveBadge>(
    find.descendant(of: chip, matching: find.byType(MoveBadge)),
  )) {
    buffer.write('[${badge.mark.name}]');
  }
  return buffer.toString();
}

String textOf(WidgetTester t, String key) {
  final text = t.widget<Text>(find.byKey(Key(key)));
  return text.data ?? text.semanticsLabel!;
}

/// Taps a control by key. First/last move and the review filters live in the
/// Options sheet, so open it when needed (and close it again after a filter).
Future<void> tap(WidgetTester t, String key) async {
  final inSheet =
      key == 'first' ||
      key == 'last' ||
      key == 'prev-flag' ||
      key.startsWith('filter-');
  if (inSheet && find.byKey(Key(key)).evaluate().isEmpty) {
    await t.tap(find.byKey(const Key('options')));
    await t.pumpAndSettle();
  }
  await t.ensureVisible(find.byKey(Key(key)));
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
  if (key.startsWith('filter-')) {
    await t.tapAt(const Offset(5, 5)); // the barrier: close the sheet
    await t.pumpAndSettle();
  }
}

/// Opens the full explanation behind the coach's bubble.
Future<void> openDetails(WidgetTester t) async {
  await t.tap(find.byKey(const Key('coach-bubble')));
  await t.pumpAndSettle();
}

Future<void> closeSheet(WidgetTester t) async {
  await t.tapAt(const Offset(5, 5)); // the barrier
  await t.pumpAndSettle();
}

/// Whether a button (any kind) is enabled.
bool enabled(WidgetTester t, String key) {
  final w = t.widget(find.byKey(Key(key)));
  if (w is IconButton) return w.onPressed != null;
  if (w is ButtonStyleButton) return w.onPressed != null;
  if (w is NextFlagButton) return w.onPressed != null;
  throw StateError('$key is a ${w.runtimeType}');
}

void main() {
  testWidgets('marks slips on the move strip', (tester) async {
    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();

    expect(strip(tester, 1), 'e4[best]');
    expect(strip(tester, 2), 'e5[best]');
    expect(strip(tester, 3), 'Nf3[best]');
    expect(strip(tester, 4), 'Nc6[blunder]'); // Black's blunder
    expect(strip(tester, 5), 'Bb5[miss]'); // White let the win go
    expect(strip(tester, 6), 'a6[best]');
  });

  testWidgets('explains the move highlighted in the strip', (tester) async {
    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();

    // Nothing has been played at the start position.
    expect(find.byKey(const Key('review-title')), findsNothing);

    await tap(tester, 'next'); // 1. e4
    expect(textOf(tester, 'current-move'), '1. e4');
    expect(textOf(tester, 'review-title'), 'e4: Best move');
    await openDetails(tester);
    expect(find.byKey(const Key('review-miss')), findsNothing);
    await closeSheet(tester);

    // Step to 3. Bb5: panel and highlighted move agree.
    for (var i = 0; i < 4; i++) {
      await tap(tester, 'next');
    }
    expect(textOf(tester, 'current-move'), '3. Bb5');
    expect(textOf(tester, 'review-title'), 'Bb5: Miss');
    await openDetails(tester);
    final detail = textOf(tester, 'review-detail');
    expect(detail, contains('Best was d4'));
    expect(detail, contains('90% → 59%'));
    expect(detail, contains('−31%'));
    expect(find.byKey(const Key('review-miss')), findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('the panel follows you back and to the last move', (
    tester,
  ) async {
    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();
    await tap(tester, 'last'); // 3... a6, the engine's move
    expect(textOf(tester, 'review-title'), 'a6: Best move');
    await tap(tester, 'prev'); // back to 3. Bb5
    expect(textOf(tester, 'review-title'), 'Bb5: Miss');
  });

  testWidgets('shows what you should have played as a blue arrow', (
    tester,
  ) async {
    List<Arrow> arrows() => tester
        .widget<Chessboard>(find.byType(Chessboard))
        .shapes
        .whereType<Arrow>()
        .toList();

    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();

    // After the blunder 3. Bb5: the engine's suggestion for Black (a6, green)
    // plus the better move White missed (d4, blue).
    for (var i = 0; i < 5; i++) {
      await tap(tester, 'next');
    }
    final pairs = arrows().map((a) => '${a.orig.name}${a.dest.name}').toSet();
    expect(pairs, {'a7a6', 'd2d4'});

    // After a best move there is only the engine's suggestion.
    await tap(tester, 'first');
    await tap(tester, 'next'); // 1. e4
    expect(arrows().map((a) => '${a.orig.name}${a.dest.name}'), ['e7e5']);
  });

  group('next / previous mistake', () {
    testWidgets('jumps to the position before your own mistake', (
      tester,
    ) async {
      await tester.pumpWidget(storyApp()); // White at the bottom
      await tester.pumpAndSettle();
      expect(textOf(tester, 'flag-counter'), '0 of 1');

      await tap(tester, 'next-flag');
      // Lands on 3.Bb5 itself: strip highlight and panel agree.
      expect(textOf(tester, 'current-move'), '3. Bb5');
      expect(textOf(tester, 'review-title'), 'Bb5: Miss');
      expect(textOf(tester, 'flag-counter'), '1 of 1');

      // Nothing further in this direction: the review ends with the lesson.
      expect(find.text('Game takeaway'), findsOneWidget);
      await tap(tester, 'next-flag');
      expect(find.byKey(const Key('takeaway')), findsOneWidget);
      expect(find.byKey(const Key('takeaway-move')), findsOneWidget);
      // Not a game of the connected account: nothing to practice.
      expect(find.byKey(const Key('takeaway-practice')), findsNothing);
      // The most costly move opens on the board.
      await closeSheet(tester);
      await tap(tester, 'last');
      await tap(tester, 'next-flag');
      await tap(tester, 'takeaway-move');
      expect(find.byKey(const Key('takeaway')), findsNothing);
      expect(textOf(tester, 'current-move'), '3. Bb5');
    });

    testWidgets('both sides adds the opponent\'s mistakes', (tester) async {
      await tester.pumpWidget(storyApp());
      await tester.pumpAndSettle();

      await tap(tester, 'filter-both');
      expect(textOf(tester, 'flag-counter'), '0 of 2');

      await tap(tester, 'next-flag'); // Black's blunder
      expect(textOf(tester, 'current-move'), '2... Nc6');
      expect(textOf(tester, 'review-title'), 'Nc6: Blunder');
      expect(textOf(tester, 'flag-counter'), '1 of 2');

      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '3. Bb5');
      expect(textOf(tester, 'flag-counter'), '2 of 2');

      await tap(tester, 'prev-flag');
      expect(textOf(tester, 'current-move'), '2... Nc6');
    });

    testWidgets('only the side at the bottom of the board is yours', (
      tester,
    ) async {
      await tester.pumpWidget(storyApp(orientation: Side.black));
      await tester.pumpAndSettle();
      // From Black's side only 2...Nc6 counts.
      expect(textOf(tester, 'flag-counter'), '0 of 1');
      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '2... Nc6');
    });

    testWidgets('flipping the board changes whose mistakes are listed', (
      tester,
    ) async {
      await tester.pumpWidget(storyApp());
      await tester.pumpAndSettle();
      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '3. Bb5'); // White's mistake

      await tap(tester, 'flip-board');
      await tap(tester, 'prev-flag'); // Black's mistake is now "yours"
      expect(textOf(tester, 'current-move'), '2... Nc6');
    });
  });

  group('good moves', () {
    testWidgets('the strip steps through your best moves', (tester) async {
      await tester.pumpWidget(storyApp()); // White at the bottom
      await tester.pumpAndSettle();

      await tap(tester, 'filter-good');
      expect(textOf(tester, 'flag-counter'), '0 of 2'); // e4 and Nf3

      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '1. e4');
      expect(textOf(tester, 'review-title'), 'e4: Best move');
      expect(textOf(tester, 'flag-counter'), '1 of 2');

      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '2. Nf3');
      expect(textOf(tester, 'flag-counter'), '2 of 2');
      // The blunder on move 3 is not in this list.
      expect(enabled(tester, 'next-flag'), isFalse);
    });

    testWidgets('both sides adds the opponent\'s good moves', (tester) async {
      await tester.pumpWidget(storyApp());
      await tester.pumpAndSettle();
      await tap(tester, 'filter-good');
      await tap(tester, 'filter-both');
      expect(textOf(tester, 'flag-counter'), '0 of 4'); // e4 e5 Nf3 a6
    });

    testWidgets('a good (not best) move is explained as fine', (tester) async {
      await tester.pumpWidget(
        storyApp(
          game: ParsedGame.fromPgn(samplePgn),
          engine: likeableEngine(cp: 14),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'next'); // 1. e4 matches the engine's move
      expect(textOf(tester, 'review-title'), 'e4: Best move');
      await openDetails(tester);
      expect(
        textOf(tester, 'review-detail'),
        startsWith("The engine's top choice"),
      );
      await closeSheet(tester);

      await tap(tester, 'next'); // 1... e5 loses a few points: good
      expect(textOf(tester, 'review-title'), 'e5: Good move');
      await openDetails(tester);
      expect(textOf(tester, 'review-detail'), 'Winning chances 49%');
      await closeSheet(tester);

      // All 17 of White's moves in the sample game are best or good.
      await tap(tester, 'filter-good');
      expect(textOf(tester, 'flag-counter'), '1 of 17');
    });
  });

  group('next miss', () {
    testWidgets('finds the lost opportunity, not the opponent\'s blunder', (
      tester,
    ) async {
      await tester.pumpWidget(storyApp());
      await tester.pumpAndSettle();

      await tap(tester, 'filter-misses');
      expect(textOf(tester, 'flag-counter'), '0 of 1');
      await tap(tester, 'next-flag');
      expect(textOf(tester, 'current-move'), '3. Bb5');
      await openDetails(tester);
      expect(find.byKey(const Key('review-miss')), findsOneWidget);
      await closeSheet(tester);

      // Even with both sides, Black's blunder is not a "miss".
      await tap(tester, 'filter-both');
      expect(textOf(tester, 'flag-counter'), '1 of 1');
    });
  });

  group('empty and in-progress states', () {
    testWidgets('says so when there are no mistakes', (tester) async {
      await tester.pumpWidget(
        storyApp(game: ParsedGame.fromPgn(samplePgn), engine: likeableEngine()),
      );
      await tester.pumpAndSettle();
      expect(textOf(tester, 'flag-counter'), 'No mistakes found');
      await tap(tester, 'next-flag');
      expect(textOf(tester, 'takeaway-title'), 'Well played!');
      expect(find.byKey(const Key('takeaway-move')), findsNothing);
      await closeSheet(tester);

      await tap(tester, 'filter-misses');
      expect(textOf(tester, 'flag-counter'), 'No misses found');
    });

    testWidgets('shows analyzing while the engine works', (tester) async {
      final gate = Completer<void>();
      await tester.pumpWidget(
        storyApp(engine: storyEngine(beforeGo: () => gate.future)),
      );
      await tester.pump();
      await tester.pump();
      expect(textOf(tester, 'flag-counter'), 'Analyzing…');
      expect(find.text('Game takeaway'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(textOf(tester, 'flag-counter'), '0 of 1');
    });
  });

  testWidgets('pictures: a miss, and the marks around it', (tester) async {
    await shell.useRealFonts(tester);
    shell.phone(tester, const Size(390, 844));
    await tester.pumpWidget(shell.shootable(storyApp()));
    await tester.pumpAndSettle();
    await tap(tester, 'next-flag');
    expect(textOf(tester, 'review-title'), 'Bb5: Miss');
    expect(tester.takeException(), isNull);
    await shell.snapshot(tester, 'viewer-miss');
  });
}
