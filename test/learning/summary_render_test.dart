import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/screens/time_class_summary_screen.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/time_control_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';
import 'learning_support.dart';
import 'profile_ui_test.dart' show sessionWith;

/// Pictures of the summary screen (only when RENDER_DIR is set) and a check
/// that nothing overflows at phone sizes.
Future<Widget> screen(
  ProfileStore store, {
  String? user = 'alice',
  TimeControlKind kind = TimeControlKind.blitz,
  double scale = 1,
}) async {
  final session = sessionWith(store, user: user);
  await session.load();
  return shootable(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        textScaler: TextScaler.linear(scale),
      ),
      child: SessionScope(
        session: session,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: knightBuddyTheme(),
          home: TimeClassSummaryScreen(initial: kind),
        ),
      ),
    ),
  );
}

void main() {
  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    Future<void> go(
      WidgetTester t,
      String name,
      ProfileStore store, {
      String? user = 'alice',
      TimeControlKind kind = TimeControlKind.blitz,
      double scale = 1,
      bool scroll = true,
      bool pick = false,
    }) async {
      await useRealFonts(t);
      phone(t, size);
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: await screen(store, user: user, kind: kind, scale: scale),
        ),
      );
      await t.pumpAndSettle();
      await snapshot(t, '$name-top-$tag');
      if (scroll &&
          find.byKey(const Key('summary-list')).evaluate().isNotEmpty) {
        await t.drag(
          find.byKey(const Key('summary-list')),
          const Offset(0, -560),
        );
        await t.pumpAndSettle();
        if (pick) {
          final box = t.getRect(find.byKey(const Key('accuracy-chart')));
          await t.tapAt(Offset(box.left + box.width * 0.62, box.center.dy));
          await t.pumpAndSettle();
        }
        await snapshot(t, '$name-mid-$tag');
        await t.drag(
          find.byKey(const Key('summary-list')),
          const Offset(0, -900),
        );
        await t.pumpAndSettle();
        await snapshot(t, '$name-bottom-$tag');
      }
      expect(t.takeException(), isNull);
    }

    testWidgets('populated at $tag', (t) async {
      final store = await summaryStore(fetched: 24, analysedCount: 14);
      await go(t, 'summary-populated', store, pick: true);
    });

    testWidgets('with opening moves at $tag', (t) async {
      final store = await summaryStore(fetched: 24, analysedCount: 14, book: 6);
      await go(t, 'summary-book', store);
      // The opening moves are a muted extra row, with a note that they count
      // in nothing else; the totals above are the same as without them.
      expect(find.text('Opening moves', skipOffstage: false), findsOneWidget);
      expect(
        find.byKey(const Key('summary-book-note'), skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('few analyzed at $tag', (t) async {
      final store = await summaryStore(fetched: 20, analysedCount: 2);
      await go(t, 'summary-few', store);
    });

    testWidgets('empty class at $tag', (t) async {
      final store = await summaryStore(tc: 'blitz');
      await go(t, 'summary-emptyclass', store, kind: TimeControlKind.rapid);
    });

    testWidgets('no account at $tag', (t) async {
      final store = ProfileStore(storage: MemoryProfileStorage());
      await go(t, 'summary-noaccount', store, user: null);
    });

    testWidgets('large text at $tag', (t) async {
      final store = await summaryStore(fetched: 24, analysedCount: 14);
      await go(t, 'summary-large', store, scale: 1.3);
    });
  }
}
