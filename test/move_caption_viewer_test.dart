import 'dart:async';

import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/fake_engine.dart' show likeableEngine;
import 'review_viewer_test.dart' show storyApp, storyEngine, tap, textOf;

void main() {
  testWidgets('shows what each move does and follows the board', (
    tester,
  ) async {
    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();

    // At the start position there is no move to explain.
    expect(find.byKey(const Key('move-caption')), findsNothing);

    await tap(tester, 'next');
    expect(textOf(tester, 'move-caption'), 'You claim space in the center.');

    await tap(tester, 'next');
    expect(
      textOf(tester, 'move-caption'),
      'Your opponent claims space in the center.',
    );

    await tap(tester, 'prev');
    expect(textOf(tester, 'move-caption'), startsWith('You claim'));
  });

  testWidgets('"you" follows the side at the bottom of the board', (
    tester,
  ) async {
    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();
    await tap(tester, 'next');
    expect(textOf(tester, 'move-caption'), contains('You claim'));

    await tap(tester, 'flip-board');
    expect(textOf(tester, 'move-caption'), contains('Your opponent claims'));
  });

  testWidgets('a blunder leads with the problem and never praises', (
    tester,
  ) async {
    await tester.pumpWidget(storyApp(orientation: Side.black));
    await tester.pumpAndSettle();
    await tap(tester, 'last');
    await tap(tester, 'prev'); // 3.Bb5, White's blunder and a miss
    await tap(tester, 'prev'); // 2...Nc6, Black's blunder
    final text = textOf(tester, 'move-caption');
    expect(
      text,
      'The game was about equal, and after Nc6 you are losing. '
      'A better move was Nf6.',
    );
    expect(text.toLowerCase(), isNot(contains('good')));
  });

  testWidgets('works while the engine is still analyzing', (tester) async {
    final gate = Completer<void>();
    await tester.pumpWidget(
      storyApp(engine: storyEngine(beforeGo: () => gate.future)),
    );
    await tester.pump();
    await tester.pump();

    await tap(tester, 'next');
    expect(textOf(tester, 'move-caption'), 'You claim space in the center.');

    // 2...Nc6 is a blunder, but there is no verdict yet: only what it does.
    await tap(tester, 'last');
    await tap(tester, 'prev');
    await tap(tester, 'prev');
    expect(
      textOf(tester, 'move-caption'),
      'Protects the pawn on e5 and develops the knight.',
    );

    gate.complete();
    await tester.pumpAndSettle();
    expect(
      textOf(tester, 'move-caption'),
      'The game was about equal, and after Nc6 your opponent is losing. '
      'A better move was Nf6.',
    );
  });

  testWidgets('a quiet move shows no caption at all', (tester) async {
    final gate = Completer<void>();
    await tester.pumpWidget(
      storyApp(
        game: ParsedGame.fromPgn('1. a3 a6 *'),
        engine: likeableEngine(beforeGo: () => gate.future),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tap(tester, 'next');
    expect(find.byKey(const Key('move-caption')), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('fits a 390x844 phone on every move', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(storyApp());
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tap(tester, 'next');
      expect(tester.takeException(), isNull);
    }
  });
}
