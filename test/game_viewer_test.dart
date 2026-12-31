import 'dart:async';

import 'package:knight_buddy/data/sample_pgn.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/models/chesscom_profile.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/fake_engine.dart';

Widget app(
  Future<UciEngine> Function() startEngine, {
  Side orientation = Side.white,
}) => EngineScope(
  startEngine: startEngine,
  child: MaterialApp(
    home: GameViewer(
      game: ParsedGame.fromPgn(samplePgn),
      initialOrientation: orientation,
    ),
  ),
);

/// First/last move live in the Options sheet.
Future<void> jump(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const Key('options')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// What the engine says about the position, from the Options sheet.
Future<String> engineSummary(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('options')));
  await tester.pumpAndSettle();
  final summary = text(tester, 'engine-summary');
  await tester.tapAt(const Offset(5, 5)); // the barrier: close the sheet
  await tester.pumpAndSettle();
  return summary;
}

String text(WidgetTester tester, String key) {
  final t = tester.widget<Text>(find.byKey(Key(key)));
  return t.data ?? t.semanticsLabel!; // icons keep the notation as the label
}

Side boardSide(WidgetTester tester) =>
    tester.widget<Chessboard>(find.byType(Chessboard)).orientation;

void main() {
  testWidgets('steps through moves with the controls', (tester) async {
    await tester.pumpWidget(app(() async => likeableEngine()));
    expect(find.text('Start position'), findsOneWidget);

    await tester.tap(find.byKey(const Key('next')));
    await tester.pump();
    expect(text(tester, 'current-move'), '1. e4');

    await jump(tester, 'last');
    await tester.pump();
    expect(text(tester, 'current-move'), '17. Rd8#');

    await jump(tester, 'first');
    await tester.pump();
    expect(find.text('Start position'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('opens from White by default and the button flips it', (
    tester,
  ) async {
    await tester.pumpWidget(app(() async => likeableEngine()));
    expect(boardSide(tester), Side.white);

    await tester.tap(find.byKey(const Key('flip-board')));
    await tester.pump();
    expect(boardSide(tester), Side.black);

    await tester.tap(find.byKey(const Key('flip-board')));
    await tester.pump();
    expect(boardSide(tester), Side.white);
    await tester.pumpAndSettle();
  });

  testWidgets('shows file and rank labels on the board', (tester) async {
    await tester.pumpWidget(app(() async => likeableEngine()));
    final board = tester.widget<Chessboard>(find.byType(Chessboard));
    expect(board.settings.enableCoordinates, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('honours the initial orientation', (tester) async {
    await tester.pumpWidget(
      app(() async => likeableEngine(), orientation: Side.black),
    );
    expect(boardSide(tester), Side.black);
    await tester.pumpAndSettle();
  });

  group('engine analysis', () {
    testWidgets('shows eval, best move and an arrow for the start position', (
      tester,
    ) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();

      final summary = await engineSummary(tester);
      expect(summary, contains('Eval +0.34'));
      expect(summary, contains('Best: e4'));
      expect(summary, contains('depth 8'));
      expect(text(tester, 'eval-bar-label'), '+0.34');
      // Analysis finished, so the progress indicator is gone.
      expect(find.byKey(const Key('analysis-progress')), findsNothing);

      final board = tester.widget<Chessboard>(find.byType(Chessboard));
      final arrow = board.shapes.single as Arrow;
      expect(arrow.orig.name, 'e2');
      expect(arrow.dest.name, 'e4');
    });

    testWidgets('eval follows the position and is from White\'s side', (
      tester,
    ) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();

      // After 1. e4 it is Black to move; +0.34 for Black = -0.34 for White.
      await tester.tap(find.byKey(const Key('next')));
      await tester.pumpAndSettle();
      expect(await engineSummary(tester), contains('Eval -0.34'));
      expect(text(tester, 'eval-bar-label'), '-0.34');
      expect(find.byKey(const Key('eval-bar')), findsOneWidget);
    });

    testWidgets('shows progress while analyzing, then hides it', (
      tester,
    ) async {
      final gate = Completer<void>();
      await tester.pumpWidget(
        app(() async => likeableEngine(beforeGo: () => gate.future)),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('analysis-progress')), findsOneWidget);
      expect(find.text('Analyzing 0/34'), findsOneWidget);
      expect(await engineSummary(tester), 'Waiting for the engine...');

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analysis-progress')), findsNothing);
    });

    testWidgets('shows a readable error when the engine cannot start', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          () async => throw const EngineException(
            'Stockfish not found. On Linux run: sudo apt install stockfish',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(text(tester, 'analysis-error'), contains('sudo apt install'));
      // Nothing was looked at, so nothing is claimed.
      expect(text(tester, 'flag-counter'), 'Not analyzed');
      // The board and move navigation still work without the engine.
      await tester.tap(find.byKey(const Key('next')));
      await tester.pump();
      expect(text(tester, 'current-move'), '1. e4');
    });

    testWidgets('a failed analysis can be tried again', (tester) async {
      var starts = 0;
      await tester.pumpWidget(
        app(
          () async => starts++ == 0
              ? throw const EngineException('The engine did not start')
              : likeableEngine(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analysis-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analysis-error')), findsNothing);
      expect(find.text('Try again'), findsNothing);
      expect(await engineSummary(tester), contains('Eval +0.34'));
    });
  });

  group('player cards', () {
    const ratedPgn =
        '[White "alice"]\n[Black "bob"]\n[WhiteElo "1500"]\n[BlackElo "1480"]\n\n'
        '1. e4 e5 *';

    Widget ratedApp({
      Side orientation = Side.white,
      Future<ChessComProfile> Function(String)? loader,
    }) => EngineScope(
      startEngine: () async => likeableEngine(),
      child: MaterialApp(
        home: GameViewer(
          game: ParsedGame.fromPgn(ratedPgn),
          initialOrientation: orientation,
          profileLoader: loader,
        ),
      ),
    );

    String cardName(WidgetTester t, String card) => t
        .widget<Text>(
          find.descendant(
            of: find.byKey(Key(card)),
            matching: find.byKey(const Key('player-name')),
          ),
        )
        .data!;

    String cardRating(WidgetTester t, String card) => t
        .widget<Text>(
          find.descendant(
            of: find.byKey(Key(card)),
            matching: find.byKey(const Key('player-rating')),
          ),
        )
        .data!;

    testWidgets('shows the side at the bottom of the board at the bottom', (
      tester,
    ) async {
      await tester.pumpWidget(ratedApp());
      await tester.pumpAndSettle();
      expect(cardName(tester, 'card-bottom'), 'alice');
      expect(cardRating(tester, 'card-bottom'), '(1500)');
      expect(cardName(tester, 'card-top'), 'bob');
      expect(cardRating(tester, 'card-top'), '(1480)');
    });

    testWidgets('cards swap when the board is flipped', (tester) async {
      await tester.pumpWidget(ratedApp(orientation: Side.black));
      await tester.pumpAndSettle();
      expect(cardName(tester, 'card-bottom'), 'bob');
      expect(cardName(tester, 'card-top'), 'alice');

      await tester.tap(find.byKey(const Key('flip-board')));
      await tester.pumpAndSettle();
      expect(cardName(tester, 'card-bottom'), 'alice');
    });

    testWidgets('no profile loader: placeholder avatars, no ratings crash', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(() async => likeableEngine()), // sample game has no ratings
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('player-rating')), findsNothing);
      expect(find.byKey(const Key('avatar-placeholder')), findsNWidgets(2));
    });

    testWidgets('loaded profiles add title and avatar', (tester) async {
      await tester.pumpWidget(
        ratedApp(
          loader: (name) async => ChessComProfile(
            username: name,
            title: name == 'bob' ? 'GM' : null,
            avatarUrl: name == 'alice' ? 'https://example.com/a.png' : null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('GM'), findsOneWidget);
      // alice has an avatar URL (the test HTTP stack fails it -> placeholder
      // again), bob has none; either way nothing throws.
      expect(find.byKey(const Key('avatar-placeholder')), findsWidgets);
    });

    testWidgets('a failing profile lookup is ignored', (tester) async {
      await tester.pumpWidget(
        ratedApp(loader: (_) async => throw Exception('offline')),
      );
      await tester.pumpAndSettle();
      expect(cardName(tester, 'card-bottom'), 'alice');
      expect(find.byKey(const Key('avatar-placeholder')), findsNWidgets(2));
    });
  });

  for (final size in const [Size(360, 640), Size(412, 915), Size(800, 400)]) {
    testWidgets('lays out without overflow at ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();
      // Flutter reports overflow as a test exception; reaching here means none.
      expect(find.byKey(const Key('card-top')), findsOneWidget);
      expect(find.byKey(const Key('card-bottom')), findsOneWidget);
      expect(find.byKey(const Key('prev')), findsOneWidget);
    });
  }

  group('captured pieces', () {
    Future<void> stepTo(WidgetTester tester, int ply) async {
      for (var i = 0; i < ply; i++) {
        await tester.tap(find.byKey(const Key('next')));
        await tester.pump();
      }
    }

    Finder inCard(String card, String key) => find.descendant(
      of: find.byKey(Key(card)),
      matching: find.byKey(Key(key)),
    );

    testWidgets('nothing is shown before the first capture', (tester) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('captured-pawn')), findsNothing);
      expect(find.byKey(const Key('material-advantage')), findsNothing);
      // The empty row still exists, so the card height doesn't change.
      expect(find.byKey(const Key('captured-row')), findsNWidgets(2));
    });

    testWidgets('a capture appears on the capturer\'s card with +1', (
      tester,
    ) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();
      await stepTo(tester, 7); // 4. dxe5: White takes a pawn

      expect(inCard('card-bottom', 'captured-pawn'), findsOneWidget);
      expect(inCard('card-bottom', 'material-advantage'), findsOneWidget);
      expect(
        tester.widget<Text>(inCard('card-bottom', 'material-advantage')).data,
        '+1',
      );
      expect(inCard('card-top', 'captured-pawn'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('stays with the right player when the board is flipped', (
      tester,
    ) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();
      await stepTo(tester, 7);

      await tester.tap(find.byKey(const Key('flip-board')));
      await tester.pump();
      // White is now the top card, and still owns the captured pawn.
      expect(inCard('card-top', 'captured-pawn'), findsOneWidget);
      expect(inCard('card-bottom', 'captured-pawn'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'is under the name in both rows, name at the top, pieces at the bottom',
      (tester) async {
        await tester.pumpWidget(app(() async => likeableEngine()));
        await tester.pumpAndSettle();

        double y(String card, String key) =>
            tester.getTopLeft(inCard(card, key)).dy;

        for (final card in ['card-top', 'card-bottom']) {
          expect(
            y(card, 'captured-row'),
            greaterThan(y(card, 'player-name') + 8),
            reason: card,
          );
        }
      },
    );

    testWidgets('going back removes the capture again', (tester) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();
      await stepTo(tester, 7);
      expect(find.byKey(const Key('captured-pawn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('prev')));
      await tester.pump();
      expect(find.byKey(const Key('captured-pawn')), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('move strip', () {
    // 120 moves (240 plies): far more than fit on screen.
    final longPgn =
        '${List.generate(60, (i) => '${i * 2 + 1}. Nf3 Nf6 ${i * 2 + 2}. Ng1 Ng8').join(' ')} *';

    Widget longApp() => EngineScope(
      startEngine: () async => likeableEngine(),
      child: MaterialApp(home: GameViewer(game: ParsedGame.fromPgn(longPgn))),
    );

    Rect rectOf(WidgetTester t, String key) => t.getRect(find.byKey(Key(key)));

    testWidgets('jumps to a move when tapped', (tester) async {
      await tester.pumpWidget(app(() async => likeableEngine()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('move-4')));
      await tester.pump();
      expect(text(tester, 'current-move'), '2... d6');
    });

    testWidgets('follows the current move through a very long game', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(longApp());
      await tester.pumpAndSettle();
      final screenWidth = tester.view.physicalSize.width;

      // The last move starts far off to the right...
      expect(rectOf(tester, 'move-240').left, greaterThan(screenWidth));

      // ...and is scrolled into view when we jump to the end.
      await jump(tester, 'last');
      await tester.pumpAndSettle();
      final last = rectOf(tester, 'move-240');
      expect(last.left, greaterThanOrEqualTo(0));
      expect(last.right, lessThanOrEqualTo(screenWidth));

      // And back to the first move.
      await jump(tester, 'first');
      await tester.pumpAndSettle();
      expect(rectOf(tester, 'move-1').left, greaterThanOrEqualTo(0));
    });

    testWidgets('a long game never overflows, even on a short screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(longApp());
      await tester.pumpAndSettle();

      // The toolbar stays pinned, and the rest is reachable by scrolling.
      expect(find.byKey(const Key('next')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('coach-card')),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.byKey(const Key('coach-card')), findsOneWidget);
    });
  });
}
