import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/screens/play_coach_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/shell_support.dart' as shell;
import 'play_support.dart';

Finder key(String k) => find.byKey(Key(k));

void main() {
  Future<AppSession> open(
    WidgetTester t, {
    Size size = const Size(390, 844),
  }) async {
    await shell.useRealFonts(t);
    shell.phone(t, size);
    SharedPreferences.setMockInitialValues({});
    final session = AppSession(
      puzzles: PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
    );
    await t.pumpWidget(
      shell.shootable(
        KnightBuddyApp(
          autoCatchUp: false,
          startEngine: () async => scriptedEngine(const {}),
          session: session,
          splashDuration: Duration.zero,
        ),
      ),
    );
    await t.pumpAndSettle();
    return session;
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
    testWidgets('from Home to a game $tag', (t) async {
      final session = await open(t, size: size);
      await shot(t, 'coach-home-$tag');
      await t.tap(key('play-coach-card'));
      await t.pumpAndSettle();
      expect(find.text('About 700'), findsOneWidget);
      await t.tap(key('coach-harder'));
      await t.pumpAndSettle();
      expect(find.text('About 750'), findsOneWidget);
      expect(session.coachLevel.levelFor(null).value, 750);
      await shot(t, 'coach-setup-$tag');
      await t.tap(find.text('White'));
      await t.pumpAndSettle();
      await t.tap(key('coach-start'));
      await t.pumpAndSettle();
      expect(find.byType(PlayCoachScreen), findsOneWidget);
      expect(find.text('Coach · about 750'), findsOneWidget);
      expect(find.textContaining('Good luck'), findsOneWidget);
    });
  }
}
