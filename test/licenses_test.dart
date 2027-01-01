import 'dart:io';

import 'package:knight_buddy/app_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell/shell_support.dart';

String _text(LicenseEntry e) => e.paragraphs.map((p) => p.text).join('\n');

void main() {
  test('LICENSE is the same complete GPL text the libraries carry', () {
    final ours = File('LICENSE').readAsStringSync();
    expect(ours, File('packages/stockfish/LICENSE').readAsStringSync());
    expect(ours, contains('GNU GENERAL PUBLIC LICENSE'));
    expect(ours, contains('17. Interpretation of Sections 15 and 16.'));
    expect(ours, contains('How to Apply These Terms to Your New Programs'));
  });

  testWidgets('every license text of our own is in the app', (t) async {
    final found = (await t.runAsync(() => appLicenses().toList()))!;
    final byName = {for (final e in found) e.packages.single: _text(e)};
    expect(byName['Knight Buddy'], contains('TERMS AND CONDITIONS'));
    expect(byName['Knight Buddy'], contains(sourceCodeUrl));
    expect(byName['Knight Buddy'], contains(authorCredit));
    expect(
      File('TRADEMARKS.md').readAsStringSync(),
      contains('Hussein Yasser'),
    );
    final accuracy = byName['Accuracy calculation (Lichess)'];
    expect(accuracy, contains('GNU AFFERO GENERAL PUBLIC LICENSE'));
    expect(accuracy, contains('END OF TERMS AND CONDITIONS'));
    expect(byName['Nunito (font)'], contains('SIL OPEN FONT LICENSE'));
    expect(byName['Comic Letters (font)'], contains('SIL OPEN FONT LICENSE'));
    expect(byName['Comic Digits (font)'], contains('Apache License'));
    expect(byName['Material Icons (font)'], contains('Attribution 4.0'));
    expect(
      byName['Chess pieces: Celtic, Fantasy'],
      contains('Copyright (c) Maurizio Monge'),
    );
  });

  testWidgets('More says the app is free software and opens the licenses', (
    t,
  ) async {
    await useRealFonts(t);
    phone(t, const Size(390, 844));
    await t.pumpWidget(shootable(testApp(testSession(user: 'alice'))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nav-more')));
    await t.pumpAndSettle();

    final row = find.byKey(const Key('more-licenses'));
    await t.scrollUntilVisible(
      row,
      200,
      scrollable: find
          .ancestor(
            of: find.text('More').first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await t.pumpAndSettle();
    final about = t.widget<Text>(find.byKey(const Key('about-licence'))).data!;
    expect(about, contains('no warranty'));
    expect(about, contains(sourceCodeUrl));
    expect(find.text('Created by Hussein Yasser'), findsOneWidget);
    await snapshot(t, 'more-licenses-row');

    await t.tap(row);
    await t.pump();
    // The licence texts are read from files, which needs real time.
    final name = find.text('Stockfish (chess engine)');
    for (var i = 0; i < 100 && name.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 100));
      final loading = find.byType(CircularProgressIndicator);
      if (loading.evaluate().isEmpty && name.evaluate().isEmpty) {
        await t.drag(find.byType(Scrollable).last, const Offset(0, -300));
      }
    }
    expect(find.byType(LicensePage), findsOneWidget);
    expect(name, findsOneWidget);
    await snapshot(t, 'licenses-page');
    await t.tap(name);
    await t.pumpAndSettle();
    expect(find.textContaining('The Stockfish developers'), findsOneWidget);
    await snapshot(t, 'licenses-stockfish');
  });
}
