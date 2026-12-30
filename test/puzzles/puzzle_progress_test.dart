import 'dart:convert';

import 'package:knight_buddy/learning/mistake_tag.dart';
import 'package:knight_buddy/puzzles/puzzle.dart';
import 'package:knight_buddy/puzzles/puzzle_progress_store.dart';
import 'package:knight_buddy/puzzles/puzzle_queue.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime(2026, 12, 18, 10);

Puzzle puzzle(
  String id, {
  List<MistakeTag> tags = const [MistakeTag.other],
  int? playedAt,
}) => Puzzle(
  id: id,
  fen: '4k3/8/8/8/8/8/8/4K3 w - - 0 1',
  solution: const ['e1e2'],
  source: PuzzleSource.own,
  tags: tags,
  playedAt: playedAt,
);

void main() {
  group('the schedule', () {
    late PuzzleProgressStore store;
    setUp(
      () => store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage()),
    );

    test('a new puzzle has no history', () {
      final p = store.progressOf('a');
      expect(p.isNew, isTrue);
      expect(p.box, 0);
      expect(p.isDue(_day), isFalse);
    });

    test('a clean solve moves up a box and waits the box\'s days', () async {
      final days = <int>[];
      for (var i = 0; i < 5; i++) {
        await store.record('a', solved: true, clean: true, now: _day);
        final p = store.progressOf('a');
        days.add(
          DateTime.fromMillisecondsSinceEpoch(p.due).difference(_day).inDays,
        );
      }
      // New -> box 2 (1 day) -> 3 (3 days) -> 4 (7) -> 5 (21) -> stays at 5.
      expect(days, [1, 3, 7, 21, 21]);
      expect(store.progressOf('a').box, 5);
      expect(store.progressOf('a').streak, 5);
      expect(store.progressOf('a').attempts, 5);
    });

    test('a wrong or helped solve goes back to box 1, due at once', () async {
      await store.record('a', solved: true, clean: true, now: _day);
      await store.record('a', solved: true, clean: true, now: _day);
      await store.record('a', solved: true, clean: false, now: _day);
      final p = store.progressOf('a');
      expect(p.box, 1);
      expect(p.streak, 0);
      expect(p.solved, isTrue);
      expect(p.isDue(_day), isTrue);
    });

    test('giving up counts as a try but not as solved', () async {
      await store.record('a', solved: false, clean: false, now: _day);
      final p = store.progressOf('a');
      expect(p.attempts, 1);
      expect(p.solved, isFalse);
      expect(p.box, 1);
      expect(store.totalSolved, 0);
    });

    test('it is due once its days have passed', () async {
      await store.record('a', solved: true, clean: true, now: _day);
      final p = store.progressOf('a');
      expect(p.isDue(_day), isFalse);
      expect(p.isDue(_day.add(const Duration(hours: 23))), isFalse);
      expect(p.isDue(_day.add(const Duration(days: 1))), isTrue);
    });
  });

  group('the streak and today\'s count', () {
    test('days in a row, ending today or yesterday', () async {
      final store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
      for (var d = 0; d < 3; d++) {
        await store.record(
          'p$d',
          solved: true,
          clean: true,
          now: _day.subtract(Duration(days: d)),
        );
      }
      expect(store.dayStreak(_day), 3);
      // Nothing yet today: the streak still counts yesterday's run.
      expect(store.dayStreak(_day.add(const Duration(days: 1))), 3);
      // A missed day breaks it.
      expect(store.dayStreak(_day.add(const Duration(days: 3))), 0);
    });

    test('solved today counts puzzles last solved today', () async {
      final store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
      await store.record('a', solved: true, clean: true, now: _day);
      await store.record(
        'b',
        solved: true,
        clean: true,
        now: _day.subtract(const Duration(days: 2)),
      );
      expect(store.solvedToday(_day), 1);
    });
  });

  group('saving', () {
    test('progress is read back, and bad data is ignored', () async {
      final storage = MemoryPuzzleProgressStorage();
      final a = PuzzleProgressStore(storage: storage);
      await a.record('x', solved: true, clean: true, now: _day);

      final b = PuzzleProgressStore(storage: storage);
      await b.load();
      expect(b.progressOf('x').box, 2);
      expect(b.totalSolved, 1);

      final broken = PuzzleProgressStore(
        storage: MemoryPuzzleProgressStorage('{{ nope'),
      );
      await broken.load();
      expect(broken.totalSolved, 0);

      final other = PuzzleProgressStore(
        storage: MemoryPuzzleProgressStorage(json.encode({'v': 99, 'p': {}})),
      );
      await other.load();
      expect(other.all, isEmpty);
    });

    test('clear forgets everything', () async {
      final store = PuzzleProgressStore(storage: MemoryPuzzleProgressStorage());
      await store.record('x', solved: true, clean: true, now: _day);
      await store.clear();
      expect(store.all, isEmpty);
      expect(store.dayStreak(_day), 0);
    });
  });

  group('the queue', () {
    Map<String, PuzzleProgress> seen(Map<String, int> dueInDays) => {
      for (final e in dueInDays.entries)
        e.key: PuzzleProgress(
          attempts: 1,
          solved: true,
          box: 2,
          lastSeen: _day.millisecondsSinceEpoch,
          due: _day.add(Duration(days: e.value)).millisecondsSinceEpoch,
        ),
    };

    test('counts what is due and what is new', () {
      final all = [puzzle('a'), puzzle('b'), puzzle('c'), puzzle('d')];
      final counts = countQueue(all, seen({'a': -1, 'b': 5}), now: _day);
      expect(counts.due, 1);
      expect(counts.fresh, 2);
      expect(counts.total, 3);
    });

    test('puzzles that are not due yet are not offered', () {
      final q = nextDue([puzzle('a')], seen({'a': 3}), now: _day);
      expect(q, isEmpty);
    });

    test('the longest overdue comes first', () {
      final all = [puzzle('a'), puzzle('b'), puzzle('c')];
      final q = nextDue(all, seen({'a': -1, 'b': -9, 'c': -3}), now: _day);
      expect([for (final p in q) p.id], ['b', 'c', 'a']);
    });

    test('new puzzles are slipped in after every two due ones', () {
      final all = [
        for (final id in ['d1', 'd2', 'd3', 'd4']) puzzle(id),
        puzzle('n1'),
        puzzle('n2'),
      ];
      final q = nextDue(
        all,
        seen({'d1': -4, 'd2': -3, 'd3': -2, 'd4': -1}),
        now: _day,
      );
      expect([for (final p in q) p.id], ['d1', 'd2', 'n1', 'd3', 'd4', 'n2']);
    });

    test('when only new ones are left they fill the queue', () {
      final all = [for (var i = 0; i < 4; i++) puzzle('n$i')];
      expect(nextDue(all, const {}, now: _day, limit: 3), hasLength(3));
    });

    test('the weak spots come first among new puzzles', () {
      final all = [
        puzzle('other', tags: const [MistakeTag.other], playedAt: 900),
        puzzle('fork', tags: const [MistakeTag.missedFork], playedAt: 100),
        puzzle('hang', tags: const [MistakeTag.hangingPiece], playedAt: 100),
      ];
      final q = nextDue(
        all,
        const {},
        weakTags: const [MistakeTag.hangingPiece, MistakeTag.missedFork],
        now: _day,
      );
      expect([for (final p in q) p.id], ['hang', 'fork', 'other']);
    });

    test('newer games come first among equal weak spots', () {
      final all = [puzzle('old', playedAt: 100), puzzle('new', playedAt: 900)];
      final q = nextDue(all, const {}, now: _day);
      expect([for (final p in q) p.id], ['new', 'old']);
    });

    test('puzzles done in this session are skipped, and the limit holds', () {
      final all = [for (var i = 0; i < 20; i++) puzzle('n$i')];
      final q = nextDue(all, const {}, now: _day, skip: {'n0', 'n1'}, limit: 5);
      expect(q, hasLength(5));
      expect(q.map((p) => p.id), isNot(contains('n0')));
    });

    test('practice again offers the longest unseen first', () {
      final all = [puzzle('a'), puzzle('b')];
      final progress = {
        'a': PuzzleProgress(attempts: 1, lastSeen: _day.millisecondsSinceEpoch),
        'b': PuzzleProgress(
          attempts: 1,
          lastSeen: _day.millisecondsSinceEpoch - 5000,
        ),
      };
      expect([for (final p in practiceAgain(all, progress)) p.id], ['b', 'a']);
    });
  });
}
