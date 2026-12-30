import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/main.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'learning_support.dart';

/// The app for `testuser` with two games, of which a run takes only the newest.
Future<ProfileStore> startApp(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'chesscom-user': 'testuser'});
  final store = ProfileStore(storage: MemoryProfileStorage());
  await store.switchTo('testuser');
  final session = AppSession(
    client: ChessComClient(httpClient: fakeTestUserChessCom(two: true)),
    profile: store,
  );
  await t.pumpWidget(
    KnightBuddyApp(
      startEngine: () async => realGameEngine(),
      session: session,
      splashDuration: Duration.zero,
      catchUpMaxGames: 1,
    ),
  );
  await settle(t);
  return store;
}

/// Lets the app and the scripted engine run to the end: a little real time
/// (the engine hands its lease back on real microtasks), then frames.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await t.pump(const Duration(milliseconds: 200));
  }
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Home says nothing about older games', (t) async {
    final store = await startApp(t);

    expect(store.games, hasLength(1), reason: 'only the newest game');
    expect(find.textContaining('older'), findsNothing);
  });

  testWidgets('the profile screen analyses the older games on request', (
    t,
  ) async {
    final store = await startApp(t);

    await t.tap(find.byKey(const Key('nav-more')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    await t.tap(find.byKey(const Key('more-profile')));
    await t.pumpAndSettle();

    final button = find.byKey(const Key('profile-analyze'));
    await t.scrollUntilVisible(button, 200);
    expect(find.text('Analyze more games'), findsOneWidget);

    await t.tap(button);
    await settle(t);

    expect(store.games, hasLength(2));
    // Nothing is left, so the button is gone.
    expect(find.byKey(const Key('profile-analyze')), findsNothing);
  });
}
