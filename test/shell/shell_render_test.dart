import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_support.dart';

/// Takes pictures of each screen (when RENDER_DIR is set) and checks the basic
/// fit at phone sizes.
void main() {
  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('home with data at $tag', (tester) async {
      await useRealFonts(tester);
      phone(tester, size);
      await tester.pumpWidget(shootable(testApp(testSession(user: 'alice'))));
      await tester.pumpAndSettle();
      await snapshot(tester, 'home-data-$tag');
      expect(tester.takeException(), isNull);
    });

    testWidgets('home without a user at $tag', (tester) async {
      await useRealFonts(tester);
      phone(tester, size);
      await tester.pumpWidget(shootable(testApp(testSession())));
      await tester.pumpAndSettle();
      await snapshot(tester, 'home-empty-$tag');
      expect(tester.takeException(), isNull);
    });

    testWidgets('home loading at $tag', (tester) async {
      await useRealFonts(tester);
      phone(tester, size);
      final hold = Completer<void>();
      await tester.pumpWidget(
        shootable(
          testApp(
            testSession(
              user: 'alice',
              api: fakeChessCom(delay: hold.future),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await snapshot(tester, 'home-loading-$tag');
      hold.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('other tabs at $tag', (tester) async {
      await useRealFonts(tester);
      phone(tester, size);
      await tester.pumpWidget(shootable(testApp(testSession(user: 'alice'))));
      await tester.pumpAndSettle();
      for (final tab in ['games', 'puzzles', 'more']) {
        await tester.tap(find.byKey(Key('nav-$tab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 900));
        await snapshot(tester, '$tab-$tag');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('viewer with no avatars', (tester) async {
    await useRealFonts(tester);
    phone(tester, const Size(390, 844));
    await tester.pumpWidget(shootable(testApp(testSession(user: 'alice'))));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const Key('recent-https://www.chess.com/game/live/1765900000'),
      ),
    );
    await tester.pumpAndSettle();
    await snapshot(tester, 'viewer');
    expect(find.byKey(const Key('avatar-placeholder')), findsNWidgets(2));
  });

  testWidgets('splash frames', (tester) async {
    await useRealFonts(tester);
    phone(tester, const Size(390, 844));
    await tester.pumpWidget(
      shootable(
        testApp(testSession(), splash: const Duration(milliseconds: 1300)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await snapshot(tester, 'splash-a');
    await tester.pump(const Duration(milliseconds: 600));
    await snapshot(tester, 'splash-b');
    await tester.pumpAndSettle();
    await snapshot(tester, 'splash-end');
    expect(find.byKey(const Key('home-header')), findsOneWidget);
  });
}
