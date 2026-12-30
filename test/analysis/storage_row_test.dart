import 'package:knight_buddy/analysis/analysis_cache.dart';
import 'package:knight_buddy/engine/engine_session.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:knight_buddy/screens/more_screen.dart' show formatBytes;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../shell/shell_support.dart';

/// A cache that only knows how big it is.
class _SizedCache implements AnalysisCache {
  _SizedCache(this.games, this.bytes);

  int games;
  int bytes;
  int clears = 0;

  @override
  Future<CacheStats> stats() async => CacheStats(games: games, bytes: bytes);

  @override
  Future<void> clear() async {
    clears++;
    games = 0;
    bytes = 0;
  }

  @override
  Future<List<PositionEval?>?> load(ParsedGame game, int depth) async => null;

  @override
  Future<void> save(
    ParsedGame game,
    int depth,
    List<PositionEval?> evals, {
    bool replace = false,
  }) async {}
}

Future<void> openMore(WidgetTester tester, AnalysisCache cache) async {
  await tester.pumpWidget(
    shootable(testApp(testSession(user: 'alice'), cache: cache)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('nav-more')));
  await tester.pumpAndSettle();
}

void main() {
  test('sizes read well', () {
    expect(formatBytes(0), '0 B');
    expect(formatBytes(900), '900 B');
    expect(formatBytes(4096), '4 KB');
    expect(formatBytes(1536 * 1024), '1.5 MB');
  });

  for (final size in const [Size(390, 844), Size(411, 914)]) {
    final tag = '${size.width.toInt()}x${size.height.toInt()}';

    testWidgets('the Storage row shows the size at $tag', (tester) async {
      await useRealFonts(tester);
      phone(tester, size);
      await openMore(tester, _SizedCache(42, 210 * 1024));
      await tester.scrollUntilVisible(
        find.byKey(const Key('more-cache-size')),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(
        tester.widget<Text>(find.byKey(const Key('more-cache-size'))).data,
        '42 games, 210 KB',
      );
      await snapshot(tester, 'more-storage-$tag');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Clear asks first, then empties the cache', (tester) async {
    final cache = _SizedCache(3, 15 * 1024);
    await openMore(tester, cache);
    await tester.scrollUntilVisible(
      find.byKey(const Key('more-cache-clear')),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.byKey(const Key('more-cache-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('more-cache-dialog')), findsOneWidget);

    await tester.tap(find.byKey(const Key('more-cache-cancel')));
    await tester.pumpAndSettle();
    expect(cache.clears, 0);

    await tester.tap(find.byKey(const Key('more-cache-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('more-cache-confirm')));
    await tester.pumpAndSettle();

    expect(cache.clears, 1);
    expect(
      tester.widget<Text>(find.byKey(const Key('more-cache-size'))).data,
      '0 games, 0 B',
    );
    // Nothing left to clear.
    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('more-cache-clear')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('no cache in the app: no Storage row', (tester) async {
    await openMore(tester, const NoAnalysisCache());
    expect(find.byKey(const Key('more-cache-size')), findsNothing);
  });
}
