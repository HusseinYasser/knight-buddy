import 'dart:math';

import 'package:knight_buddy/engine/engine_scope.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/play/coach_level.dart';
import 'package:knight_buddy/puzzles/puzzle_judge.dart';
import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/screens/game_viewer.dart';
import 'package:knight_buddy/screens/home_screen.dart';
import 'package:knight_buddy/screens/import_screen.dart';
import 'package:knight_buddy/screens/more_screen.dart';
import 'package:knight_buddy/screens/play_coach_screen.dart';
import 'package:knight_buddy/screens/play_setup_screen.dart';
import 'package:knight_buddy/screens/puzzle_solver_screen.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/san_text.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../learning/learning_support.dart';
import '../learning/profile_ui_test.dart' show sessionWith;
import '../play/play_support.dart';
import '../puzzles/puzzles_support.dart' show ladder;
import '../shell/shell_support.dart';

const _pgn =
    '[White "averyveryverylongusername1"]\n[Black "another_long_username_22"]\n'
    '[WhiteElo "2105"]\n[BlackElo "1987"]\n[WhiteTitle "GM"]\n\n'
    '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nd4 4. Nxe5 Qg5 5. Nxf7 Qxg2 6. Rf1 Qxe4+ '
    '7. Be2 Nf3# 0-1';

final _screens = <String, Widget Function()>{
  'home': () => Scaffold(body: HomeScreen(onOpenTab: (_) {})),
  'more': () => const Scaffold(body: MoreScreen()),
  'play setup': () => const PlaySetupScreen(),
  'import': () => const ImportScreen(),
  'coach game': () => PlayCoachScreen(
    user: Side.white,
    level: CoachLevel(700),
    pause: Duration.zero,
    random: Random(1),
  ),
  'puzzle': () =>
      PuzzleSolverScreen(puzzles: [ladder()], judge: const StrictJudge()),
  'game': () => GameViewer(game: ParsedGame.fromPgn(_pgn), initialIndex: 8),
};

Future<void> _show(
  WidgetTester t,
  Widget screen,
  Size size,
  double scale,
) async {
  await useRealFonts(t);
  phone(t, size);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    SessionScope(
      session: sessionWith(await populatedStore()),
      child: EngineScope(
        startEngine: () async => scriptedEngine(knightScript),
        child: shootable(MaterialApp(theme: knightBuddyTheme(), home: screen)),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(844, 390),
    Size(640, 360),
  ]) {
    for (final scale in const [1.0, 1.3, 2.0]) {
      for (final MapEntry(key: name, value: screen) in _screens.entries) {
        testWidgets('$name fits ${size.width}x${size.height} at $scale', (
          t,
        ) async {
          // An overflow is an exception, which fails the test.
          await _show(t, screen(), size, scale);
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 30));
        });
      }
    }
  }

  for (final size in const [Size(640, 360), Size(740, 360), Size(568, 320)]) {
    testWidgets('the review fits ${size.width}x${size.height} with the '
        "phone's own bars", (t) async {
      t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      await _show(t, _screens['game']!(), size, 1);
      expect(
        t.getRect(find.byKey(const Key('card-bottom'))).bottom,
        lessThanOrEqualTo(size.height - 24),
      );
      await snapshot(t, 'review-side-${size.width.toInt()}');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }

  testWidgets('on a phone on its side the coach game can still be resigned', (
    t,
  ) async {
    await _show(t, _screens['coach game']!(), const Size(844, 390), 1);
    final resign = find.byKey(const Key('coach-resign'));
    await t.ensureVisible(resign);
    await t.pump();
    expect(resign.hitTestable(), findsOneWidget);
  });

  testWidgets('a move in the text is enlarged once, like the words', (t) async {
    await useRealFonts(t);
    Future<double> moveHeight(double scale) async {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const Center(
              child: SanText('Nf3 wins', style: TextStyle(fontSize: 20)),
            ),
          ),
        ),
      );
      final piece = find.text('f3');
      final box = t.renderObject<RenderBox>(piece);
      return MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      ).height;
    }

    final normal = await moveHeight(1);
    expect(await moveHeight(2), closeTo(normal * 2, 2));
  });
}
