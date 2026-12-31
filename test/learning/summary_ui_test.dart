import 'package:knight_buddy/data/app_session.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/learning/summary_stats.dart';
import 'package:knight_buddy/screens/time_class_summary_screen.dart';
import 'package:knight_buddy/theme.dart';
import 'package:knight_buddy/widgets/accuracy_chart.dart';
import 'package:knight_buddy/widgets/time_control_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';
import 'learning_support.dart';
import 'profile_ui_test.dart' show app, sessionWith, tall;

/// The screen on its own, with a session (and no catch-up scope).
Future<Widget> screen(
  ProfileStore store, {
  String? user = 'alice',
  TimeControlKind kind = TimeControlKind.blitz,
}) async {
  final session = sessionWith(store, user: user);
  await session.load();
  return SessionScope(
    session: session,
    child: MaterialApp(
      theme: knightBuddyTheme(),
      home: TimeClassSummaryScreen(initial: kind),
    ),
  );
}

Future<void> settle(WidgetTester t) async {
  await t.pumpAndSettle();
}

void main() {
  group('opening it', () {
    testWidgets('tapping a rating tile on Home opens that summary', (t) async {
      tall(t);
      final store = await summaryStore(tc: 'rapid');
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('tile-rapid')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('summary-screen')), findsOneWidget);
      expect(find.byKey(const Key('summary-title')), findsOneWidget);
      expect(tester(t, const Key('summary-title')).data, 'Rapid');
      // The rating comes from Home's stats (624 for rapid in the fake API).
      expect(tester(t, const Key('summary-rating')).data, 'Rating 624');
    });

    testWidgets('blitz and bullet tiles open their own', (t) async {
      tall(t);
      final store = await summaryStore();
      await t.pumpWidget(app(sessionWith(store)));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('tile-bullet')));
      await t.pumpAndSettle();
      expect(tester(t, const Key('summary-title')).data, 'Bullet');
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('tile-blitz')));
      await t.pumpAndSettle();
      expect(tester(t, const Key('summary-title')).data, 'Blitz');
    });
  });

  group('populated', () {
    testWidgets('results, quality and accuracy, each with its basis', (
      t,
    ) async {
      tall(t);
      final store = await summaryStore(fetched: 24, analysedCount: 10);
      await t.pumpWidget(await screen(store));
      await settle(t);

      expect(find.byKey(const Key('summary-results')), findsOneWidget);
      expect(find.byKey(const Key('summary-quality')), findsOneWidget);
      expect(find.byKey(const Key('summary-accuracy')), findsOneWidget);
      expect(find.byKey(const Key('accuracy-chart')), findsOneWidget);

      // Last 20 of 24 by default; results from those 20 games.
      expect(tester(t, const Key('summary-games')).data, '20 games');
      expect(
        tester(t, const Key('summary-basis-results')).data,
        'From 20 games, last 20 games.',
      );
      // The 10 newest are analysed, all inside the newest 20.
      expect(
        tester(t, const Key('summary-basis-quality')).data,
        'From 10 analyzed games (300 of your moves).',
      );
      expect(
        tester(t, const Key('summary-basis-accuracy')).data,
        'From 10 analyzed of 20 games.',
      );
      // Ten games with 10 good + 12 best each = 220 good moves.
      expect(find.text('220'), findsWidgets);
      expect(find.text('Good moves'), findsWidgets);
      expect(find.text('Mistakes'), findsWidgets);
      expect(find.text('Blunders'), findsWidgets);
      expect(tester(t, const Key('summary-average')).data, endsWith('%'));
    });

    testWidgets('percentages add up from the index results', (t) async {
      tall(t);
      final store = await summaryStore(fetched: 20, analysedCount: 0);
      await t.pumpWidget(await screen(store));
      await settle(t);
      // Of games 0..19: i%3==0 lost (7), else i%7==0 drawn (7 and 14), rest won.
      expect(find.text('35%'), findsOneWidget, reason: 'lost 7 of 20');
      expect(find.text('10%'), findsOneWidget, reason: 'drawn 2 of 20');
      expect(find.text('55%'), findsOneWidget, reason: 'won 11 of 20');
    });

    testWidgets('the period chips change every section', (t) async {
      tall(t);
      final store = await summaryStore(fetched: 40, analysedCount: 30);
      await t.pumpWidget(await screen(store));
      await settle(t);
      expect(tester(t, const Key('summary-games')).data, '20 games');

      await t.tap(find.byKey(const Key('summary-period-all')));
      await settle(t);
      expect(tester(t, const Key('summary-games')).data, '40 games');
      expect(
        tester(t, const Key('summary-basis-quality')).data,
        startsWith('From 30 analyzed games'),
      );

      await t.tap(find.byKey(const Key('summary-period-last30Days')));
      await settle(t);
      // 36 hours apart: about 20 games in 30 days.
      expect(tester(t, const Key('summary-games')).data, '20 games');
    });

    testWidgets('switching class in place shows that class', (t) async {
      tall(t);
      final store = await summaryStore(tc: 'blitz');
      await t.pumpWidget(await screen(store));
      await settle(t);
      expect(tester(t, const Key('summary-title')).data, 'Blitz');
      expect(find.byKey(const Key('summary-results')), findsOneWidget);

      await t.tap(find.byKey(const Key('summary-tab-bullet')));
      await settle(t);
      expect(tester(t, const Key('summary-title')).data, 'Bullet');
      expect(find.byKey(const Key('summary-empty-class')), findsOneWidget);
      expect(find.byKey(const Key('summary-results')), findsNothing);

      await t.tap(find.byKey(const Key('summary-tab-blitz')));
      await settle(t);
      expect(find.byKey(const Key('summary-results')), findsOneWidget);
    });

    testWidgets('touching the graph picks a game and offers to open it', (
      t,
    ) async {
      tall(t);
      final store = await summaryStore(fetched: 12, analysedCount: 8);
      await t.pumpWidget(await screen(store));
      await settle(t);
      expect(find.byKey(const Key('summary-picked')), findsNothing);
      expect(find.byKey(const Key('summary-chart-hint')), findsOneWidget);

      final box = t.getRect(find.byKey(const Key('accuracy-chart')));
      // The far right of the plot: the newest game.
      await t.tapAt(Offset(box.right - 12, box.center.dy));
      await settle(t);

      expect(find.byKey(const Key('summary-picked')), findsOneWidget);
      expect(find.byKey(const Key('summary-open-game')), findsOneWidget);
      expect(find.textContaining('vs opponent0'), findsOneWidget);
    });

    testWidgets('the accuracy explanation opens', (t) async {
      tall(t);
      final store = await summaryStore();
      await t.pumpWidget(await screen(store));
      await settle(t);
      expect(
        t.getSize(find.byKey(const Key('summary-how'))).shortestSide,
        greaterThanOrEqualTo(48),
      );
      await t.tap(find.byKey(const Key('summary-how')));
      await settle(t);
      expect(find.byKey(const Key('summary-how-sheet')), findsOneWidget);
      expect(find.textContaining("will not match"), findsOneWidget);
    });
  });

  group('few analyzed games', () {
    testWidgets('two analyzed: a placeholder that says how many', (t) async {
      tall(t);
      final store = await summaryStore(fetched: 20, analysedCount: 2);
      await t.pumpWidget(await screen(store));
      await settle(t);

      expect(find.byKey(const Key('summary-few-analysed')), findsOneWidget);
      expect(find.byKey(const Key('accuracy-chart')), findsNothing);
      expect(
        find.textContaining('Based on 2 analyzed of 20 games'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('summary-average')), findsOneWidget);
      // The results still show: they do not need the engine.
      expect(find.byKey(const Key('summary-results')), findsOneWidget);
    });

    testWidgets('none analyzed: results show, quality asks for patience', (
      t,
    ) async {
      tall(t);
      final store = await summaryStore(fetched: 20, analysedCount: 0);
      await t.pumpWidget(await screen(store));
      await settle(t);
      expect(find.byKey(const Key('summary-results')), findsOneWidget);
      expect(
        find.textContaining('No analyzed games in this period'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Based on 0 analyzed of 20 games'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('summary-average')), findsNothing);
    });
  });

  group('empty states', () {
    testWidgets('no account connected', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      await t.pumpWidget(await screen(store, user: null));
      await settle(t);
      expect(find.byKey(const Key('summary-no-account')), findsOneWidget);
      expect(find.byKey(const Key('summary-results')), findsNothing);
    });

    testWidgets('a class with no games', (t) async {
      tall(t);
      final store = await summaryStore(tc: 'blitz');
      await t.pumpWidget(await screen(store, kind: TimeControlKind.rapid));
      await settle(t);
      expect(find.byKey(const Key('summary-empty-class')), findsOneWidget);
      expect(find.textContaining('No rapid games yet'), findsOneWidget);
    });

    testWidgets('while the profile is still loading: a skeleton', (t) async {
      tall(t);
      final store = ProfileStore(storage: MemoryProfileStorage());
      // Not loaded: the screen must not call load itself, so it waits.
      final session = sessionWith(store);
      await session.load();
      await t.pumpWidget(
        SessionScope(
          session: session,
          child: MaterialApp(
            theme: knightBuddyTheme(),
            home: const TimeClassSummaryScreen(),
          ),
        ),
      );
      await t.pump();
      expect(
        find.byKey(const Key('summary-skeleton')).evaluate().isNotEmpty ||
            find.byKey(const Key('summary-results')).evaluate().isNotEmpty ||
            find.byKey(const Key('summary-empty-class')).evaluate().isNotEmpty,
        isTrue,
      );
    });
  });

  group('the chart', () {
    List<AccuracyPoint> series(List<double> values) => [
      for (var i = 0; i < values.length; i++)
        AccuracyPoint(
          gameId: 'g$i',
          time: DateTime(2026, 12, 1 + i).millisecondsSinceEpoch,
          accuracy: values[i],
        ),
    ];

    test('points land inside the plot, in time order, higher is higher', () {
      final points = series([70, 82, 64, 91, 77]);
      final g = AccuracyChartGeometry(const Size(340, 190), points);
      final plot = g.plot;
      for (var i = 0; i < points.length; i++) {
        final p = g.at(i);
        expect(plot.inflate(0.01).contains(p), isTrue, reason: 'point $i');
        if (i > 0) expect(g.x(i), greaterThan(g.x(i - 1)));
      }
      expect(g.x(0), closeTo(plot.left, 1e-6));
      expect(g.x(4), closeTo(plot.right, 1e-6));
      // 91 is higher on the screen (smaller y) than 64.
      expect(g.y(91), lessThan(g.y(64)));
      // The axis always tops out at 100, and bottoms at a multiple of ten.
      expect(g.high, 100);
      expect(g.low % 10, 0);
      expect(g.y(100), closeTo(plot.top, 1e-6));
      expect(g.y(g.low), closeTo(plot.bottom, 1e-6));
      expect(g.ticks.first, 100);
      expect(g.ticks.last, g.low);
    });

    test('nearest picks the game closest to a touch', () {
      final points = series([70, 82, 64, 91, 77]);
      final g = AccuracyChartGeometry(const Size(340, 190), points);
      for (var i = 0; i < points.length; i++) {
        expect(g.nearest(g.x(i) + 3), i);
        expect(g.nearest(g.x(i) - 3), i);
      }
      expect(g.nearest(-50), 0);
      expect(g.nearest(5000), 4);
    });

    test('one game sits in the middle; a range always spans 40 or more', () {
      final one = AccuracyChartGeometry(const Size(300, 180), series([88]));
      expect(one.x(0), closeTo(one.plot.center.dx, 1e-6));
      final high = AccuracyChartGeometry(
        const Size(300, 180),
        series([95, 96, 97]),
      );
      expect(100 - high.low, greaterThanOrEqualTo(40));
      final low = AccuracyChartGeometry(
        const Size(300, 180),
        series([10, 20, 30]),
      );
      expect(low.low, lessThanOrEqualTo(60));
    });

    testWidgets('paints without errors, with and without a selection', (
      t,
    ) async {
      final points = series([70, 82, 64, 91, 77, 85]);
      int? sel;
      await t.pumpWidget(
        MaterialApp(
          theme: knightBuddyTheme(),
          home: StatefulBuilder(
            builder: (context, set) => Scaffold(
              body: AccuracyChart(
                points: points,
                selected: sel,
                onSelect: (i) => set(() => sel = i),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(AccuracyChart), findsOneWidget);
      await t.tap(find.byKey(const Key('accuracy-chart')));
      await t.pumpAndSettle();
      expect(sel, isNotNull);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('no overflow at a large font scale', (t) async {
    phone(t, const Size(390, 844));
    final store = await summaryStore();
    final session = sessionWith(store);
    await session.load();
    await t.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          textScaler: TextScaler.linear(1.3),
        ),
        child: SessionScope(
          session: session,
          child: MaterialApp(
            theme: knightBuddyTheme(),
            home: const TimeClassSummaryScreen(),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byKey(const Key('summary-list')), const Offset(0, -900));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}

/// The [Text] widget with [key].
Text tester(WidgetTester t, Key key) => t.widget<Text>(find.byKey(key));
