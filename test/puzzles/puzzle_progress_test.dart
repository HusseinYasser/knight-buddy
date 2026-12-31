import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:knight_buddy/analysis/move_review.dart' show MoveQuality;
import 'package:knight_buddy/learning/game_profile.dart';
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

/// A puzzle from half-move [ply] of [game].
Puzzle fromGame(
  String game,
  int ply, {
  MistakeTag tag = MistakeTag.hangingPiece,
  int playedAt = 100,
  double winLoss = 0.4,
}) {
  const fen = '4k3/8/8/8/8/8/8/4K3 w - - 0 1';
  return Puzzle(
    id: '$game#$ply',
    fen: fen,
    solution: const ['e1e2'],
    source: PuzzleSource.own,
    tags: [tag],
    playedAt: playedAt,
    gameId: game,
    ply: ply,
    mistake: FlaggedMove(
      gameId: game,
      ply: ply,
      fenBefore: fen,
      playedUci: 'e1d1',
      evalLossCp: 300,
      winLoss: winLoss,
      quality: MoveQuality.blunder,
      isMiss: false,
      tags: [tag],
      phase: GamePhase.middlegame,
      color: Side.white,
      timestamp: playedAt,
    ),
  );
}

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

    test(
      'a wrong or helped solve goes back to box 1, due in a few hours',
      () async {
        await store.record('a', solved: true, clean: true, now: _day);
        await store.record('a', solved: true, clean: true, now: _day);
        await store.record('a', solved: true, clean: false, now: _day);
        final p = store.progressOf('a');
        expect(p.box, 1);
        expect(p.streak, 0);
        expect(p.solved, isTrue);
        // Not in the next session, but later that day.
        expect(p.isDue(_day.add(const Duration(minutes: 30))), isFalse);
        expect(p.isDue(_day.add(const Duration(hours: 4))), isTrue);
      },
    );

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

    group('a session of new puzzles is varied', () {
      const hang = MistakeTag.hangingPiece;
      const fork = MistakeTag.missedFork;
      const weak = [hang, fork, MistakeTag.missedCapture];
      List<Puzzle> next(
        List<Puzzle> all, {
        Map<String, PuzzleProgress> progress = const {},
        int limit = 10,
      }) => nextDue(all, progress, weakTags: weak, now: _day, limit: limit);
      int about(List<Puzzle> q, MistakeTag tag) =>
          q.where((p) => p.tags.first == tag).length;

      /// [n] puzzles about [tag], each from a game of its own.
      List<Puzzle> many(MistakeTag tag, int n) => [
        for (var i = 0; i < n; i++)
          fromGame('${tag.name}$i', 21, tag: tag, playedAt: 100 - i),
      ];

      test('at most four of ten are about one weak spot', () {
        final q = next([
          ...many(hang, 20),
          ...many(fork, 5),
          ...many(MistakeTag.missedCapture, 5),
        ]);
        expect(q, hasLength(10));
        expect(about(q, hang), 4);
        expect(about(q, fork), 4);
        expect(about(q, MistakeTag.missedCapture), 2);
        // The most common one first, and never twice in a row here.
        expect(q.first.tags.first, hang);
        for (var i = 1; i < q.length; i++) {
          expect(q[i].tags.first, isNot(q[i - 1].tags.first));
        }
      });

      test('with only one weak spot, that one fills the session', () {
        expect(next(many(hang, 20)), hasLength(10));
        // Another one goes in between, not at the end.
        final q = next([...many(hang, 20), ...many(fork, 1)]);
        expect(about(q, hang), 9);
        expect(q[1].tags.first, fork);
      });

      test('one puzzle from a game while there are other games', () {
        final long = [
          for (final ply in [11, 21, 31, 41])
            fromGame('long', ply, playedAt: 900),
        ];
        final q = next([...long, ...many(hang, 5)], limit: 4);
        expect(q.where((p) => p.gameId == 'long'), hasLength(1));
        // On its own the same game may fill the session.
        expect(next(long), hasLength(4));
      });

      test('a game that is reviewed again gives no new puzzle beside it', () {
        final all = [
          fromGame('a', 11, playedAt: 900),
          fromGame('b', 11),
          fromGame('a', 41, playedAt: 900),
          fromGame('c', 11),
        ];
        final q = next(all, progress: seen({'a#11': -2, 'b#11': -1}), limit: 3);
        expect([for (final p in q) p.id], ['a#11', 'b#11', 'c#11']);
      });

      test('of two that are nearly the same position, the costlier first', () {
        final all = [
          fromGame('g', 21, winLoss: 0.3),
          fromGame('g', 23, winLoss: 0.6),
          fromGame('g', 41, winLoss: 0.2),
        ];
        expect(
          [for (final p in next(all)) p.id],
          ['g#23', 'g#41', 'g#21'],
          reason: 'the near one comes when nothing else is left',
        );
        // Also once the costlier one has been solved.
        final later = next(all, progress: seen({'g#23': 5}), limit: 1);
        expect([for (final p in later) p.id], ['g#41']);
      });

      test('the same puzzles in any order give the same session', () {
        final all = [...many(hang, 12), ...many(fork, 6)];
        expect(
          [for (final p in next(all.reversed.toList())) p.id],
          [for (final p in next(all)) p.id],
        );
      });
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
