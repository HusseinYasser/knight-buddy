import 'dart:convert';

import 'package:knight_buddy/learning/game_index.dart';
import 'package:knight_buddy/learning/game_profile.dart';
import 'package:knight_buddy/learning/profile_buckets.dart';
import 'package:knight_buddy/learning/profile_store.dart';
import 'package:knight_buddy/learning/summary_stats.dart';
import 'package:knight_buddy/models/chesscom_game.dart';
import 'package:knight_buddy/models/parsed_game.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';

final now = DateTime.utc(2026, 12, 19, 12);
int daysAgo(num d) =>
    now.subtract(Duration(minutes: (d * 1440).round())).millisecondsSinceEpoch;

GameIndexEntry entry(
  String id,
  num ago, {
  String tc = 'blitz',
  GameOutcome outcome = GameOutcome.win,
  Side color = Side.white,
  int? rating,
}) => GameIndexEntry(
  id: id,
  endTime: daysAgo(ago),
  timeClass: tc,
  outcome: outcome,
  color: color,
  opponent: 'opp',
  ownRating: rating,
);

GameProfile analysed(
  String id,
  num ago, {
  String tc = 'blitz',
  double accuracy = 80,
  QualityCounts counts = const QualityCounts(best: 10, good: 8, mistake: 1),
  GameOutcome outcome = GameOutcome.win,
  Side color = Side.white,
  bool old = false,
}) => GameProfile(
  id: id,
  color: color,
  playedAt: daysAgo(ago),
  userMoves: 19,
  flagged: const [],
  opponent: 'opp',
  timeClass: old ? null : tc,
  outcome: old ? null : outcome,
  accuracy: old ? null : accuracy,
  counts: old ? null : counts,
);

void main() {
  group('time class', () {
    test('from the TimeControl tag, the way chess.com groups them', () {
      expect(timeClassFromControl('60'), 'bullet');
      expect(timeClassFromControl('60+1'), 'bullet');
      expect(timeClassFromControl('120+1'), 'bullet');
      expect(timeClassFromControl('180'), 'blitz');
      expect(timeClassFromControl('300'), 'blitz');
      expect(timeClassFromControl('300+5'), 'blitz');
      expect(timeClassFromControl('600'), 'rapid');
      expect(timeClassFromControl('1800'), 'rapid');
      expect(timeClassFromControl('1/86400'), 'daily');
      expect(timeClassFromControl('-'), 'other');
      expect(timeClassFromControl(null), 'other');
      expect(timeClassFromControl('abc'), 'other');
    });

    test('outcome from the Result tag', () {
      expect(outcomeFromResult('1-0', Side.white), GameOutcome.win);
      expect(outcomeFromResult('1-0', Side.black), GameOutcome.loss);
      expect(outcomeFromResult('0-1', Side.black), GameOutcome.win);
      expect(outcomeFromResult('1/2-1/2', Side.white), GameOutcome.draw);
      expect(outcomeFromResult('*', Side.white), isNull);
      expect(outcomeFromResult(null, Side.white), isNull);
    });
  });

  group('results', () {
    test('percentages and counts from the index, per colour', () {
      final index = [
        entry('a', 1, outcome: GameOutcome.win),
        entry('b', 2, outcome: GameOutcome.win, color: Side.black),
        entry('c', 3, outcome: GameOutcome.loss),
        entry('d', 4, outcome: GameOutcome.draw, color: Side.black),
      ];
      final s = summarize(
        index: index,
        analysed: const [],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.fetched, 4);
      expect((s.results.wins, s.results.losses, s.results.draws), (2, 1, 1));
      expect(s.results.winShare, 0.5);
      expect(s.results.lossShare, 0.25);
      expect(s.results.drawShare, 0.25);
      expect(s.asWhite.games, 2);
      expect(s.asWhite.wins, 1);
      expect(s.asBlack.games, 2);
      expect(s.asBlack.draws, 1);
      expect(s.analysed, 0);
      expect(s.hasQuality, isFalse);
    });

    test('only the asked time class counts', () {
      final index = [
        entry('a', 1, tc: 'rapid'),
        entry('b', 2, tc: 'blitz'),
        entry('c', 3, tc: 'bullet'),
        entry('d', 4, tc: 'daily'),
      ];
      for (final tc in summaryTimeClasses) {
        expect(
          summarize(
            index: index,
            analysed: const [],
            timeClass: tc,
            now: now,
          ).fetched,
          1,
        );
      }
    });

    test('no games: empty, not a divide by zero', () {
      final s = summarize(
        index: const [],
        analysed: const [],
        timeClass: 'rapid',
        now: now,
      );
      expect(s.fetched, 0);
      expect(s.results.winShare, 0);
      expect(s.hasResults, isFalse);
      expect(s.accuracy.average, isNull);
      expect(s.ratingNow, isNull);
    });

    test('an analyzed game the index has not seen still counts, once', () {
      final s = summarize(
        index: [entry('a', 1)],
        analysed: [analysed('a', 1), analysed('b', 2)],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.fetched, 2, reason: 'a (both lists) and b (analyzed only)');
      expect(s.analysed, 2);
    });

    test('the rating is the newest game\'s', () {
      final s = summarize(
        index: [entry('a', 5, rating: 500), entry('b', 1, rating: 520)],
        analysed: const [],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.ratingNow, 520);
    });
  });

  group('periods', () {
    final index = [for (var i = 0; i < 30; i++) entry('g$i', i + 0.5)];

    test('last 20 takes the newest twenty', () {
      final s = summarize(
        index: index,
        analysed: const [],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.fetched, 20);
    });

    test('last 30 days drops older games', () {
      final long = [...index, entry('old', 45), entry('older', 90)];
      final s = summarize(
        index: long,
        analysed: const [],
        timeClass: 'blitz',
        period: SummaryPeriod.last30Days,
        now: now,
      );
      expect(s.fetched, 30);
    });

    test('all takes everything', () {
      final s = summarize(
        index: [...index, entry('old', 400)],
        analysed: const [],
        timeClass: 'blitz',
        period: SummaryPeriod.all,
        now: now,
      );
      expect(s.fetched, 31);
    });

    test('the period applies to move quality and accuracy too', () {
      final games = [
        for (var i = 0; i < 25; i++) analysed('g$i', i + 0.5, accuracy: 70),
      ];
      final s = summarize(
        index: [for (var i = 0; i < 25; i++) entry('g$i', i + 0.5)],
        analysed: games,
        timeClass: 'blitz',
        now: now,
      );
      expect(s.fetched, 20);
      expect(s.analysed, 20);
      expect(s.accuracy.points, hasLength(20));
    });
  });

  group('move quality and accuracy', () {
    test('totals, good moves and per-game averages', () {
      final s = summarize(
        index: [entry('a', 1), entry('b', 2)],
        analysed: [
          analysed(
            'a',
            1,
            counts: const QualityCounts(
              best: 10,
              good: 5,
              mistake: 2,
              blunder: 1,
            ),
          ),
          analysed(
            'b',
            2,
            counts: const QualityCounts(
              best: 6,
              good: 4,
              inaccuracy: 3,
              blunder: 1,
            ),
          ),
        ],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.analysed, 2);
      expect(s.quality.goodMoves, 25);
      expect(s.quality.mistake, 2);
      expect(s.quality.blunder, 2);
      expect(s.quality.inaccuracy, 3);
      expect(s.movesJudged, 32);
      expect(s.perGame(s.quality.blunder), 1);
    });

    test('accuracy series is oldest first, with average, best and worst', () {
      final s = summarize(
        index: [entry('a', 1), entry('b', 2), entry('c', 3)],
        analysed: [
          analysed('a', 1, accuracy: 90),
          analysed('b', 2, accuracy: 60),
          analysed('c', 3, accuracy: 75),
        ],
        timeClass: 'blitz',
        now: now,
      );
      expect([for (final p in s.accuracy.points) p.gameId], ['c', 'b', 'a']);
      expect(s.accuracy.average, closeTo(75, 1e-9));
      expect(s.accuracy.best!.gameId, 'a');
      expect(s.accuracy.worst!.gameId, 'b');
      expect(s.accuracy.enoughForGraph, isTrue);
      final ma = s.accuracy.movingAverage(window: 2);
      expect(ma, [75, 67.5, 75]);
    });

    test('fewer than three analyzed games is not enough for a graph', () {
      final s = summarize(
        index: [entry('a', 1), entry('b', 2)],
        analysed: [analysed('a', 1), analysed('b', 2)],
        timeClass: 'blitz',
        now: now,
      );
      expect(s.accuracy.enoughForGraph, isFalse);
      expect(s.accuracy.average, isNotNull);
    });

    test(
      'records from before the summaries count in results, not accuracy',
      () {
        final s = summarize(
          index: [entry('a', 1), entry('b', 2)],
          analysed: [analysed('a', 1), analysed('b', 2, old: true)],
          timeClass: 'blitz',
          now: now,
        );
        expect(s.fetched, 2);
        expect(s.analysed, 1);
        expect(s.accuracy.points, hasLength(1));
        expect(s.quality.total, 19);
      },
    );
  });

  group('the saved profile', () {
    test('a game round-trips through JSON, with every new field', () {
      final g = GameProfile(
        id: 'x',
        color: Side.black,
        playedAt: 5,
        userMoves: 20,
        flagged: const [],
        timeClass: 'rapid',
        outcome: GameOutcome.draw,
        accuracy: 83.44,
        counts: const QualityCounts(best: 7, good: 6, miss: 1),
        ownRating: 600,
        opponentRating: 640,
      );
      final back = GameProfile.fromJson(jsonDecode(jsonEncode(g.toJson())))!;
      expect(back.timeClass, 'rapid');
      expect(back.outcome, GameOutcome.draw);
      expect(back.accuracy, closeTo(83.4, 0.001));
      expect(back.counts!.best, 7);
      expect(back.counts!.miss, 1);
      expect(back.ownRating, 600);
      expect(back.opponentRating, 640);
      expect(back.needsReanalysis, isFalse);
    });

    test('a version 2 record loads and is flagged for re-analysis', () {
      final v2 = {'id': 'old', 'c': 'b', 'at': 1, 'n': 20, 'm': <Object?>[]};
      final g = GameProfile.fromJson(v2)!;
      expect(g.needsReanalysis, isTrue);
      expect(g.timeClass, isNull);
      expect(g.outcome, isNull);
    });

    test('store: index and games persist; a v2 document still loads', () async {
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);
      await store.switchTo('alice');
      await store.recordIndex([
        entry('a', 1),
        entry('b', 2),
      ], owner: store.bucket);
      await store.record(analysed('a', 1), owner: store.bucket);

      final again = ProfileStore(storage: storage);
      await again.switchTo('alice');
      expect(again.index.map((e) => e.id), ['a', 'b']);
      expect(again.games.single.accuracy, 80);
      expect(again.needsReanalysis('a'), isFalse);

      // A document written by the build before this one.
      final legacy = MemoryProfileStorage();
      legacy.byBucket['alice'] = jsonEncode({
        'v': 2,
        'games': [
          {
            'id': 'https://www.chess.com/game/live/1',
            'c': 'w',
            'at': 1,
            'n': 10,
            'pg': '[White "alice"]\n[Black "bob"]\n\n1. e4 e5 *',
            'm': <Object?>[],
          },
        ],
      });
      final loaded = ProfileStore(storage: legacy);
      await loaded.switchTo('alice');
      expect(loaded.games, hasLength(1));
      expect(loaded.index, isEmpty);
      expect(loaded.reanalysisCount, 1);
    });

    test('the index is per account and capped', () async {
      final storage = MemoryProfileStorage();
      final store = ProfileStore(storage: storage);
      await store.switchTo('alice');
      await store.recordIndex([entry('a', 1)], owner: store.bucket);
      await store.switchTo('bob');
      expect(store.index, isEmpty);
      await store.switchTo('alice');
      expect(store.index, hasLength(1));

      await store.recordIndex([
        for (var i = 0; i < ProfileStore.maxIndex + 20; i++)
          entry('g$i', i + 2),
      ], owner: store.bucket);
      expect(store.index, hasLength(ProfileStore.maxIndex));
      expect(store.index.first.id, 'a', reason: 'the newest is kept');
    });

    test(
      'recording the same index twice does not rewrite or duplicate',
      () async {
        final store = ProfileStore(storage: MemoryProfileStorage());
        await store.switchTo('alice');
        var notified = 0;
        store.addListener(() => notified++);
        await store.recordIndex([entry('a', 1)], owner: store.bucket);
        final first = notified;
        await store.recordIndex([entry('a', 1)], owner: store.bucket);
        expect(notified, first);
        expect(store.index, hasLength(1));
      },
    );

    test('merging two profile documents keeps both indexes', () {
      final a = jsonEncode({
        'v': 3,
        'games': <Object?>[],
        'index': [entry('x', 1).toJson()],
      });
      final b = jsonEncode({
        'v': 3,
        'games': <Object?>[],
        'index': [entry('y', 2).toJson()],
      });
      final merged = jsonDecode(ProfileMigration.mergeProfileJson(a, b)) as Map;
      expect(
        {for (final e in merged['index'] as List) (e as Map)['id']},
        {'x', 'y'},
      );
    });
  });

  test(
    'a game from the viewer gets its time class and result from the PGN',
    () {
      const pgn = '''
[Event "Live Chess"]
[White "alice"]
[Black "bob"]
[Result "0-1"]
[TimeControl "180"]
[WhiteElo "500"]
[BlackElo "520"]

1. e4 e5 2. Nf3 Nc6 0-1''';
      final game = ParsedGame.fromPgn(pgn);
      expect(timeClassOf(game), 'blitz');
      expect(
        outcomeFromResult(game.headers['Result'], Side.black),
        GameOutcome.win,
      );
    },
  );
}
