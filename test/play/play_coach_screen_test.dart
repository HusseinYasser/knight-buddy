import 'dart:math';

import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/engine/uci_engine.dart';
import 'package:knight_buddy/play/coach_level.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/play_coach_screen.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/coach_says.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/shell_support.dart' as shell;
import 'play_support.dart';

Finder key(String k) => find.byKey(Key(k));

/// What the coach says now.
String said(WidgetTester t) => t.widget<CoachSays>(find.byType(CoachSays)).text;

void main() {
  Future<AppSession> open(
    WidgetTester t,
    Map<String, (String, int)> script, {
    Side user = Side.white,
    int level = 2000,
    Size size = const Size(390, 844),
  }) async {
    await shell.useRealFonts(t);
    shell.phone(t, size);
    SharedPreferences.setMockInitialValues({});
    final session = AppSession();
    Future<UciEngine> start() async => scriptedEngine(script);
    await t.pumpWidget(
      shell.shootable(
        SessionScope(
          session: session,
          child: EngineScope(
            startEngine: start,
            child: MaterialApp(
              theme: knightBuddyTheme(),
              debugShowCheckedModeBanner: false,
              home: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PlayCoachScreen(
                          user: user,
                          level: CoachLevel(level),
                          pause: Duration.zero,
                          random: Random(1),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return session;
  }

  Future<void> move(
    WidgetTester t,
    String uci, {
    Side bottom = Side.white,
  }) async {
    final box = t.getRect(key('coach-board'));
    final sq = box.width / 8;
    Offset at(String s) {
      final f = s.codeUnitAt(0) - 97;
      final r = int.parse(s[1]) - 1;
      return box.topLeft +
          Offset(
            ((bottom == Side.white ? f : 7 - f) + 0.5) * sq,
            ((bottom == Side.white ? 7 - r : r) + 0.5) * sq,
          );
    }

    await t.tapAt(at(uci.substring(0, 2)));
    await t.pump();
    await t.tapAt(at(uci.substring(2, 4)));
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await t.pump(const Duration(milliseconds: 400));
    await shell.snapshot(t, name);
  }

  for (final size in [const Size(390, 844), const Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('a mistake, what the coach says, and a take-back $tag', (
      t,
    ) async {
      await open(t, knightScript, size: size);
      expect(find.textContaining('Good luck'), findsOneWidget);
      final board = t.getRect(key('coach-board'));
      expect(board.width, size.width);
      await shot(t, 'coach-start-$tag');

      await move(t, 'b1c3');
      await move(t, 'a2a3');
      await move(t, 'a3a4');
      expect(said(t), contains('takes your knight'));
      await shot(t, 'coach-slip-$tag');

      // Looking back at earlier moves, without touching the game.
      await t.tap(key('coach-prev'));
      await t.pumpAndSettle();
      expect(find.text('3. a4'), findsOneWidget);
      expect(said(t), contains('takes your knight'));
      await t.tap(key('coach-prev'));
      await t.pumpAndSettle();
      expect(find.text('2... d4'), findsOneWidget);
      expect(said(t), isNot(contains('takes your knight')));
      await shot(t, 'coach-back-$tag');
      await move(t, 'c3b1'); // Not from an earlier position.
      expect(find.text('2... d4'), findsOneWidget);
      await t.tap(key('coach-first'));
      await t.pumpAndSettle();
      expect(find.text('Start'), findsOneWidget);
      expect(said(t), contains('Good luck'));
      expect(t.getRect(key('coach-board')), board);
      await t.tap(key('coach-last'));
      await t.pumpAndSettle();
      expect(find.text('3... dxc3'), findsOneWidget);

      await t.tap(key('coach-take-back'));
      await t.pumpAndSettle();
      expect(said(t), 'Your move.');
      await move(t, 'c3b1');
      // Whatever the coach says, the board stays where it was.
      expect(t.getRect(key('coach-board')), board);
    });

    testWidgets('winning raises the level; review and play again $tag', (
      t,
    ) async {
      final session = await open(
        t,
        foolsMate,
        user: Side.black,
        level: 1500,
        size: size,
      );
      // At 1500 the scripted moves are all but certain.
      await move(t, 'e7e5', bottom: Side.black);
      await move(t, 'd8h4', bottom: Side.black);
      expect(said(t), 'Checkmate. You win! Coach level now 1550');
      expect(session.coachLevel.levelFor(null).value, 1550);
      await shot(t, 'coach-won-$tag');

      await t.tap(key('coach-review'));
      await t.pumpAndSettle();
      expect(find.byType(GameViewer), findsOneWidget);
      // A coach game is no chess.com game: it stays out of the profile.
      expect(session.profile.games, isEmpty);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();

      await t.tap(key('coach-again'));
      await t.pumpAndSettle();
      expect(find.text('Coach · about 1550'), findsOneWidget);
      expect(said(t), contains('Good luck'));
    });
  }

  for (final size in const [Size(360, 780), Size(411, 914), Size(430, 932)]) {
    testWidgets('the board sits in the middle of the screen $size', (t) async {
      t.view.padding = const FakeViewPadding(top: 32, bottom: 24);
      addTearDown(t.view.resetPadding);
      await open(t, const {}, size: size);
      final board = t.getCenter(key('coach-board'));
      expect(board.dy, closeTo(size.height / 2, 1));
    });
  }

  testWidgets('leaving in the middle of a game asks first', (t) async {
    await open(t, const {});
    await move(t, 'e2e4');
    await t.tap(key('coach-close'));
    await t.pumpAndSettle();
    expect(find.text('Leave this game? It will not be saved.'), findsOneWidget);
    await t.tap(find.text('Keep playing'));
    await t.pumpAndSettle();
    expect(key('coach-board'), findsOneWidget);
    await t.tap(key('coach-close'));
    await t.pumpAndSettle();
    await t.tap(key('coach-confirm'));
    await t.pumpAndSettle();
    expect(key('coach-board'), findsNothing);
  });

  testWidgets('a small screen with large text still fits', (t) async {
    await open(t, knightScript, size: const Size(320, 568));
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    await move(t, 'b1c3');
    await move(t, 'a2a3');
    expect(t.takeException(), isNull);
  });
}
