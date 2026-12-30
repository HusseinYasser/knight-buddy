import 'dart:async';

import 'package:knight_buddy/coach/caching_coach_client.dart';
import 'package:knight_buddy/coach/coach_client.dart';
import 'package:knight_buddy/coach/coach_request.dart';
import 'package:knight_buddy/coach/fake_coach_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'coach_fixtures.dart';

/// Lets a test decide when (and how) each call finishes.
class ScriptedCoach implements CoachClient {
  final List<Completer<CoachExplanation>> pending = [];
  int calls = 0;

  @override
  Future<CoachExplanation> explain(CoachRequest request) {
    calls++;
    final c = Completer<CoachExplanation>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  group('FakeCoachClient', () {
    test('explains from the computed facts', () async {
      final fake = FakeCoachClient();
      final e = await fake.explain(bxa3Request());
      expect(e.text, contains('Black played Bxa3'));
      expect(e.text, contains('captures a knight'));
      expect(e.text, contains('The engine preferred Bg4+'));
      expect(e.text, contains('forced checkmate in 2'));
      expect(e.fromCache, isFalse);
    });

    test('the best move is praised', () async {
      final e = await FakeCoachClient().explain(
        bxa3Request(playedUci: 'd7g4', playedSan: 'Bg4+'),
      );
      expect(e.text, startsWith('Bg4+ is the best move here'));
    });

    test('is deterministic and records what it was asked', () async {
      final fake = FakeCoachClient();
      final a = await fake.explain(bxa3Request());
      final b = await fake.explain(bxa3Request());
      expect(a.text, b.text);
      expect(fake.calls, 2);
      expect(fake.requests.first.playedSan, 'Bxa3');
    });

    test('can be slow', () async {
      final fake = FakeCoachClient(delay: const Duration(milliseconds: 30));
      final watch = Stopwatch()..start();
      await fake.explain(bxa3Request());
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(25));
    });

    test('can fail', () async {
      final fake = FakeCoachClient(
        failWith: const CoachException('No connection'),
      );
      await expectLater(
        fake.explain(bxa3Request()),
        throwsA(
          isA<CoachException>().having(
            (e) => e.message,
            'message',
            'No connection',
          ),
        ),
      );
      expect(fake.calls, 1);
    });
  });

  group('CachingCoachClient', () {
    test('asks the inner coach once for the same move', () async {
      final inner = FakeCoachClient();
      final cache = CachingCoachClient(inner);

      final first = await cache.explain(bxa3Request());
      final second = await cache.explain(bxa3Request());

      expect(inner.calls, 1);
      expect(first.fromCache, isFalse);
      expect(second.fromCache, isTrue);
      expect(second.text, first.text);
      expect(cache.size, 1);
    });

    test(
      'a different move, best move or rating is a different entry',
      () async {
        final inner = FakeCoachClient();
        final cache = CachingCoachClient(inner);

        await cache.explain(bxa3Request());
        await cache.explain(bxa3Request(playedUci: 'd7g4', playedSan: 'Bg4+'));
        await cache.explain(bxa3Request(playerRating: 700));
        expect(inner.calls, 3);
        expect(cache.size, 3);
      },
    );

    test('move counters in the FEN do not matter, the position does', () async {
      final inner = FakeCoachClient();
      final cache = CachingCoachClient(inner);

      await cache.explain(bxa3Request());
      // Same position reached later in the game: other clocks, same board.
      await cache.explain(
        bxa3Request(
          fen: 'r2k1b1r/pp1b1ppp/7n/8/2qn4/N6N/PP1P2PP/R1BKR3 b - - 9 30',
        ),
      );
      expect(inner.calls, 1);
    });

    test('concurrent identical requests share one call', () async {
      final inner = ScriptedCoach();
      final cache = CachingCoachClient(inner);

      final a = cache.explain(bxa3Request());
      final b = cache.explain(bxa3Request());
      expect(inner.calls, 1);

      inner.pending.single.complete(const CoachExplanation('hello'));
      expect((await a).text, 'hello');
      expect((await b).text, 'hello');
      expect(inner.calls, 1);
    });

    test('failures are not cached, so a retry asks again', () async {
      final inner = ScriptedCoach();
      final cache = CachingCoachClient(inner);

      final failing = cache.explain(bxa3Request());
      inner.pending[0].completeError(const CoachException('Timed out'));
      await expectLater(failing, throwsA(isA<CoachException>()));
      expect(cache.size, 0);

      final retry = cache.explain(bxa3Request());
      expect(inner.calls, 2);
      inner.pending[1].complete(const CoachExplanation('ok'));
      expect((await retry).text, 'ok');
      expect(cache.size, 1);
    });

    test(
      'a failure reaches every waiter and clears the in-flight call',
      () async {
        final inner = ScriptedCoach();
        final cache = CachingCoachClient(inner);

        final a = cache.explain(bxa3Request());
        final b = cache.explain(bxa3Request());
        inner.pending.single.completeError(const CoachException('Offline'));
        await expectLater(a, throwsA(isA<CoachException>()));
        await expectLater(b, throwsA(isA<CoachException>()));

        cache.explain(bxa3Request());
        expect(inner.calls, 2);
      },
    );

    test('clear forgets everything', () async {
      final inner = FakeCoachClient();
      final cache = CachingCoachClient(inner);
      await cache.explain(bxa3Request());
      cache.clear();
      await cache.explain(bxa3Request());
      expect(inner.calls, 2);
    });
  });
}
