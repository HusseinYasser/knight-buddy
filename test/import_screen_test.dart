import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'engine/fake_engine.dart';

Widget app() => KnightBuddyApp(
  autoCatchUp: false,
  startEngine: () async => likeableEngine(),
  splashDuration: Duration.zero,
  session: AppSession(),
);

Future<void> openImport(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(app());
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('analyze-game')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sample game opens in the viewer', (tester) async {
    await openImport(tester);
    await tester.tap(find.byKey(const Key('sample')));
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();
    expect(find.text('Start position'), findsOneWidget);
    expect(find.byKey(const Key('app-logo')), findsOneWidget);
  });

  testWidgets('shows an error for a bad PGN', (tester) async {
    await openImport(tester);
    await tester.enterText(find.byKey(const Key('pgn-input')), '1. e4 e4');
    await tester.tap(find.byKey(const Key('open')));
    await tester.pump();
    expect(find.textContaining('Illegal move'), findsOneWidget);
  });
}
