import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/screens/chesscom_screen.dart';
import 'package:knight_buddy/services/chesscom_client.dart';
import 'package:knight_buddy/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../shell/shell_support.dart';
import 'learning_support.dart';

void main() {
  Future<AppSession> lookUp(WidgetTester t, {String? connected}) async {
    await useRealFonts(t);
    phone(t, const Size(390, 844));
    SharedPreferences.setMockInitialValues({'chesscom-user': ?connected});
    final session = AppSession(
      profile: ProfileStore(storage: MemoryProfileStorage()),
    );
    await session.load();
    await t.pumpWidget(
      shootable(
        SessionScope(
          session: session,
          child: MaterialApp(
            theme: knightBuddyTheme(),
            home: ChessComScreen(
              client: ChessComClient(httpClient: fakeTestUserChessCom()),
            ),
          ),
        ),
      ),
    );
    await t.enterText(find.byKey(const Key('username-input')), 'testuser');
    await t.tap(find.byKey(const Key('load-games')));
    await t.pumpAndSettle();
    return session;
  }

  testWidgets('looking a player up does not switch the account', (t) async {
    final session = await lookUp(t, connected: 'alice');
    expect(session.username, 'alice');
    expect(session.profile.bucket, 'alice');
    expect(find.byKey(const Key('lookup-note')), findsOneWidget);
    await snapshot(t, 'lookup-other');

    // Only Connect does, and then the note has nothing more to say.
    await t.tap(find.byKey(const Key('lookup-connect')));
    await t.pumpAndSettle();
    expect(session.username, 'testuser');
    expect(session.profile.bucket, 'testuser');
    expect(find.byKey(const Key('lookup-note')), findsNothing);
  });

  testWidgets('with no account, the note asks to connect', (t) async {
    final session = await lookUp(t);
    expect(session.username, isNull);
    expect(find.textContaining('Is this you?'), findsOneWidget);
  });

  testWidgets('the own games need no note', (t) async {
    await lookUp(t, connected: 'TestUser');
    expect(find.byKey(const Key('lookup-note')), findsNothing);
  });
}
