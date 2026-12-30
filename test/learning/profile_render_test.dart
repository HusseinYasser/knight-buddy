import 'dart:async';

import 'package:knight_buddy/learning/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';
import 'learning_support.dart';
import 'profile_ui_test.dart' show app, openMoreProfile, sessionWith;

/// Pictures of the new screens (only when RENDER_DIR is set) and a check that
/// nothing overflows at phone sizes.
void main() {
  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('profile, populated, at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = await populatedStore();
      await t.pumpWidget(shootable(app(sessionWith(store))));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      await snapshot(t, 'profile-populated-$tag');
      expect(t.takeException(), isNull);
    });

    testWidgets('profile, empty, at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(shootable(app(sessionWith(store))));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      await snapshot(t, 'profile-empty-$tag');
      expect(t.takeException(), isNull);
    });

    testWidgets('home with the card at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = await populatedStore();
      await t.pumpWidget(shootable(app(sessionWith(store))));
      await t.pumpAndSettle();
      await snapshot(t, 'home-top-$tag');
      await t.drag(find.byType(ListView).first, const Offset(0, -400));
      await t.pumpAndSettle();
      await snapshot(t, 'home-scrolled-$tag');
      expect(t.takeException(), isNull);
    });

    testWidgets('more tab at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = await populatedStore();
      await t.pumpWidget(shootable(app(sessionWith(store))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('nav-more')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 900));
      await snapshot(t, 'more-$tag');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('profile, analyzing, and with real data', (t) async {
    await useRealFonts(t);
    phone(t, const Size(390, 844));
    final store = ProfileStore(storage: MemoryProfileStorage());
    final hold = Completer<void>();
    await t.pumpWidget(
      shootable(
        app(
          sessionWith(store, user: 'testuser', realGame: true),
          realEngine: true,
          gate: () => hold.future,
        ),
      ),
    );
    await t.pumpAndSettle();
    await openMoreProfile(t);
    await t.tap(find.byKey(const Key('profile-analyze')));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 200));
    await snapshot(t, 'profile-analyzing');
    await t.tap(find.byKey(const Key('profile-cancel')));
    await t.pumpAndSettle();
    hold.complete();
    await t.pump(const Duration(minutes: 2));
  });

  testWidgets('profile with the real game', (t) async {
    await useRealFonts(t);
    phone(t, const Size(390, 844));
    final store = ProfileStore(storage: MemoryProfileStorage());
    await t.pumpWidget(
      shootable(
        app(
          sessionWith(store, user: 'testuser', realGame: true),
          realEngine: true,
        ),
      ),
    );
    await t.pumpAndSettle();
    await openMoreProfile(t);
    await t.tap(find.byKey(const Key('profile-analyze')));
    await t.pumpAndSettle();
    await snapshot(t, 'profile-real');
    expect(t.takeException(), isNull);
  });
}
