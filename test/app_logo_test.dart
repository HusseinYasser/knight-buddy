import 'dart:io' as io;

import 'package:knight_buddy/widgets/app_logo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the full logo is the knight plus the two-tone name', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: AppLogo())));
    expect(find.byKey(const Key('app-logo-knight')), findsOneWidget);
    expect(find.bySemanticsLabel('Knight Buddy'), findsOneWidget);
    expect(find.textContaining('Knight', findRichText: true), findsOneWidget);
  });

  testWidgets('compact shows only the knight', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: AppLogo(compact: true))),
    );
    expect(find.byKey(const Key('app-logo-knight')), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('the lockup scales down instead of overflowing', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 90, child: AppLogo(size: 36))),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(
      t.getSize(find.byKey(const Key('app-logo'))).width,
      lessThanOrEqualTo(90),
    );
  });

  test(
    'the knight art and launcher icon files exist and the art is declared',
    () {
      expect(io.File(knightAsset).existsSync(), isTrue);
      expect(io.File('pubspec.yaml').readAsStringSync(), contains(knightAsset));
      const res = 'android/app/src/main/res';
      for (final f in [
        'mipmap-anydpi-v26/ic_launcher.xml',
        'mipmap-anydpi-v26/ic_launcher_round.xml',
        'mipmap-xxxhdpi/ic_launcher_foreground.png',
        'mipmap-xxxhdpi/ic_launcher_monochrome.png',
        'mipmap-mdpi/ic_launcher_round.png',
        'drawable-xxhdpi/launch_knight.png',
      ]) {
        expect(io.File('$res/$f').existsSync(), isTrue, reason: f);
      }
    },
  );
}
