import 'package:knight_buddy/learning/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';
import 'learning_support.dart';
import 'profile_ui_test.dart' show app, openMoreProfile, sessionWith;

/// Pictures of the profile and its owner (only when RENDER_DIR
/// is set), and a check that nothing overflows at phone sizes.
void main() {
  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('profile with its owner, at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = await populatedStore(user: 'alice');
      await t.pumpWidget(shootable(app(sessionWith(store))));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      await snapshot(t, 'profile-owner-$tag');
      expect(find.text('Profile: alice'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('profile of nobody, at $tag', (t) async {
      await useRealFonts(t);
      phone(t, size);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(shootable(app(sessionWith(store, user: null))));
      await t.pumpAndSettle();
      await openMoreProfile(t);
      await snapshot(t, 'profile-nobody-$tag');
      expect(t.takeException(), isNull);
    });
  }
}
