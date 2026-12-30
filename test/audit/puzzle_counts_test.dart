import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PuzzleProgressStore store() =>
      PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());

  test('"Today" counts puzzles solved today, not ones failed today', () async {
    final s = store();
    await s.record(
      'a',
      solved: true,
      clean: true,
      now: DateTime(2026, 5, 1, 12),
    );
    final today = DateTime(2026, 5, 8, 12);
    await s.record('a', solved: false, clean: false, now: today);
    expect(s.solvedToday(today), 0);
    expect(s.totalSolved, 1, reason: 'it was solved once');

    await s.record('b', solved: true, clean: false, now: today);
    expect(s.solvedToday(today), 1);
    // Failing it later the same day does not undo the solve.
    await s.record('b', solved: false, clean: false, now: today);
    expect(s.solvedToday(today), 1);
    expect(s.solvedToday(DateTime(2026, 5, 9, 1)), 0);
  });

  test('"Today" survives a restart, and reads progress saved before', () async {
    final storage = MemoryPuzzleProgressStorage();
    final today = DateTime(2026, 5, 8, 12);
    final first = PuzzleProgressStore(storage: storage);
    await first.record('a', solved: true, clean: true, now: today);
    final second = PuzzleProgressStore(storage: storage);
    await second.load();
    expect(second.solvedToday(today), 1);

    final ms = today.millisecondsSinceEpoch;
    final old = PuzzleProgressStore(
      storage: MemoryPuzzleProgressStorage(
        '{"v":1,"p":{"x":{"a":1,"s":true,"k":1,"b":2,"l":$ms,"d":$ms}},'
        '"d":["2026-05-08"]}',
      ),
    );
    await old.load();
    expect(old.solvedToday(today), 1);
    expect(old.totalSolved, 1);
  });

  // Fails in a time zone with daylight saving when a day is taken to be 24
  // hours (run with TZ=Africa/Cairo or TZ=Europe/London to see it).
  test('the day streak holds on every day of the year', () async {
    for (
      var d = DateTime(2026, 1, 5);
      d.year == 2026;
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      final s = store();
      for (var back = 1; back <= 3; back++) {
        await s.record(
          'p$back',
          solved: true,
          clean: true,
          now: DateTime(d.year, d.month, d.day - back, 12),
        );
      }
      expect(s.dayStreak(DateTime(d.year, d.month, d.day, 9)), 3, reason: '$d');
    }
  });
}
