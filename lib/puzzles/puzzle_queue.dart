import '../learning/mistake_tag.dart';
import 'puzzle.dart';
import 'puzzle_progress_store.dart';

/// How many puzzles wait: [due] have been seen and are due again, [fresh] have
/// never been tried.
class QueueCounts {
  const QueueCounts({required this.due, required this.fresh});

  final int due;
  final int fresh;

  int get total => due + fresh;
}

/// How far down the user's weak-spot list the puzzle's first tag is (0 = the
/// most common weakness), or a large number if none of its tags is on it.
int weakRank(Puzzle puzzle, List<MistakeTag> weakTags) {
  var best = 1 << 20;
  for (final tag in puzzle.tags) {
    final i = weakTags.indexOf(tag);
    if (i >= 0 && i < best) best = i;
  }
  return best;
}

/// What is waiting: puzzles that are due again and puzzles never tried.
QueueCounts countQueue(
  List<Puzzle> puzzles,
  Map<String, PuzzleProgress> progress, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  var due = 0;
  var fresh = 0;
  for (final p in puzzles) {
    final state = progress[p.id];
    if (state == null || state.isNew) {
      fresh++;
    } else if (state.isDue(at)) {
      due++;
    }
  }
  return QueueCounts(due: due, fresh: fresh);
}

/// What keeps a session varied.
abstract final class SessionRules {
  /// At most this share of the new puzzles is about the same weak spot, as long
  /// as there are others.
  static const maxShare = 0.4;

  /// Mistakes this many half-moves apart, by the same side in one game, are
  /// nearly the same position.
  static const nearPlies = 4;
}

/// The puzzles to do next, at most [limit].
///
/// Puzzles that are due again come first (the longest overdue first), with a
/// new one slipped in after every two of them so the session stays fresh. New
/// ones are chosen by [_varied]. Puzzles in [skip] (already done in this
/// session) are left out. Puzzles that are not due yet are never offered here.
List<Puzzle> nextDue(
  List<Puzzle> puzzles,
  Map<String, PuzzleProgress> progress, {
  List<MistakeTag> weakTags = const [],
  DateTime? now,
  int limit = 10,
  Set<String> skip = const {},
}) {
  final at = now ?? DateTime.now();
  final due = <Puzzle>[];
  final fresh = <Puzzle>[];
  for (final p in puzzles) {
    if (skip.contains(p.id)) continue;
    final state = progress[p.id];
    if (state == null || state.isNew) {
      fresh.add(p);
    } else if (state.isDue(at)) {
      due.add(p);
    }
  }
  due.sort((a, b) {
    final byDue = progress[a.id]!.due.compareTo(progress[b.id]!.due);
    if (byDue != 0) return byDue;
    final byRank = weakRank(a, weakTags).compareTo(weakRank(b, weakTags));
    return byRank != 0 ? byRank : a.id.compareTo(b.id);
  });

  // Two due, then one new; whichever runs out, the other fills the rest.
  var news = 0;
  for (var i = 0, d = 0; i < limit; i++) {
    if (d < due.length && (i % 3 != 2 || news >= fresh.length)) {
      d++;
    } else {
      news++;
    }
  }
  final reviews = due.take(limit).toList();
  final chosen = _varied(
    fresh,
    weakTags,
    news,
    beside: reviews,
    echoes: _echoes(puzzles),
  );

  final out = <Puzzle>[];
  var d = 0;
  var f = 0;
  while (out.length < limit && (d < reviews.length || f < chosen.length)) {
    final wantNew = (out.length % 3 == 2) || d >= reviews.length;
    if (wantNew && f < chosen.length) {
      out.add(chosen[f++]);
    } else if (d < reviews.length) {
      out.add(reviews[d++]);
    } else {
      out.add(chosen[f++]);
    }
  }
  return out;
}

/// Chooses [count] of the [fresh] puzzles for one session: the user's most
/// common weak spots first and the newest game first, but not ten times the
/// same lesson. A weak spot gets at most [SessionRules.maxShare] of the places,
/// and a game one place (counting the reviews [beside] them). The same weak
/// spot does not come twice in a row when another one can go between.
///
/// Rules that leave places empty are dropped, the one about games first. Of
/// two mistakes that are nearly the same position, the costlier one comes
/// first, and the other one only when nothing else is left.
List<Puzzle> _varied(
  List<Puzzle> fresh,
  List<MistakeTag> weakTags,
  int count, {
  required List<Puzzle> beside,
  required Set<String> echoes,
}) {
  if (count <= 0 || fresh.isEmpty) return const [];
  final pool = [...fresh]
    ..sort((a, b) {
      final byRank = weakRank(a, weakTags).compareTo(weakRank(b, weakTags));
      if (byRank != 0) return byRank;
      final byGame = (b.playedAt ?? 0).compareTo(a.playedAt ?? 0);
      return byGame != 0 ? byGame : a.id.compareTo(b.id);
    });
  final perSpot = (count * SessionRules.maxShare).ceil();
  final spots = <int, int>{};
  final games = {for (final p in beside) ?p.gameId};
  final picked = <Puzzle>{};

  void fill({required bool oneSpot, required bool oneGame, bool all = false}) {
    for (final p in pool) {
      if (picked.length >= count) return;
      final spot = weakRank(p, weakTags);
      if (picked.contains(p) || (!all && echoes.contains(p.id))) continue;
      if (oneSpot && (spots[spot] ?? 0) >= perSpot) continue;
      if (oneGame && games.contains(p.gameId)) continue;
      picked.add(p);
      spots[spot] = (spots[spot] ?? 0) + 1;
      if (p.gameId case final id?) games.add(id);
    }
  }

  fill(oneSpot: true, oneGame: true);
  fill(oneSpot: true, oneGame: false);
  fill(oneSpot: false, oneGame: true);
  fill(oneSpot: false, oneGame: false);
  fill(oneSpot: false, oneGame: false, all: true);

  // Take turns: the weak spot with the most puzzles left, the most common one
  // when equal.
  final waiting = <int, List<Puzzle>>{};
  for (final p in picked) {
    (waiting[weakRank(p, weakTags)] ??= []).add(p);
  }
  final out = <Puzzle>[];
  int? last;
  while (waiting.isNotEmpty) {
    final others = [
      for (final spot in waiting.keys)
        if (spot != last || waiting.length == 1) spot,
    ];
    last = others.reduce((a, b) {
      final byLeft = waiting[b]!.length.compareTo(waiting[a]!.length);
      return byLeft < 0 || (byLeft == 0 && a < b) ? a : b;
    });
    out.add(waiting[last]!.removeAt(0));
    if (waiting[last]!.isEmpty) waiting.remove(last);
  }
  return out;
}

/// The [puzzles] that are nearly the position of a costlier one: the
/// same side of the same game, at most [SessionRules.nearPlies] later or
/// earlier.
Set<String> _echoes(List<Puzzle> puzzles) {
  final byGame = <String, List<Puzzle>>{};
  for (final p in puzzles) {
    if (p.gameId case final id? when p.ply != null) {
      (byGame['$id ${p.side.name}'] ??= []).add(p);
    }
  }
  final echoes = <String>{};
  for (final game in byGame.values) {
    if (game.length < 2) continue;
    final kept = <Puzzle>[];
    double cost(Puzzle p) => p.mistake?.winLoss ?? 0;
    game.sort((a, b) {
      final byCost = cost(b).compareTo(cost(a));
      return byCost != 0 ? byCost : a.ply!.compareTo(b.ply!);
    });
    for (final p in game) {
      final near = kept.any(
        (k) => (k.ply! - p.ply!).abs() <= SessionRules.nearPlies,
      );
      near ? echoes.add(p.id) : kept.add(p);
    }
  }
  return echoes;
}

/// When nothing is due and nothing is new: every puzzle, the one seen longest
/// ago first, for the "practise anyway" button.
List<Puzzle> practiceAgain(
  List<Puzzle> puzzles,
  Map<String, PuzzleProgress> progress, {
  int limit = 10,
  Set<String> skip = const {},
}) {
  final list =
      [
        for (final p in puzzles)
          if (!skip.contains(p.id)) p,
      ]..sort((a, b) {
        final la = progress[a.id]?.lastSeen ?? 0;
        final lb = progress[b.id]?.lastSeen ?? 0;
        return la != lb ? la.compareTo(lb) : a.id.compareTo(b.id);
      });
  return list.take(limit).toList();
}
