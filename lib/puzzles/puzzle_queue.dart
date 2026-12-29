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

/// The puzzles to do next, at most [limit].
///
/// Puzzles that are due again come first (the longest overdue first), with a
/// new one slipped in after every two of them so the session stays fresh; new
/// puzzles are ordered by how much they are about the user's [weakTags]
/// (most common weakness first), then newest game first. Puzzles in [skip]
/// (already done in this session) are left out. Puzzles that are not due yet
/// are never offered here.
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
  fresh.sort((a, b) {
    final byRank = weakRank(a, weakTags).compareTo(weakRank(b, weakTags));
    if (byRank != 0) return byRank;
    final byGame = (b.playedAt ?? 0).compareTo(a.playedAt ?? 0);
    return byGame != 0 ? byGame : a.id.compareTo(b.id);
  });

  final out = <Puzzle>[];
  var d = 0;
  var f = 0;
  while (out.length < limit && (d < due.length || f < fresh.length)) {
    // Two due, then one new; whichever runs out, the other fills the rest.
    final wantNew = (out.length % 3 == 2) || d >= due.length;
    if (wantNew && f < fresh.length) {
      out.add(fresh[f++]);
    } else if (d < due.length) {
      out.add(due[d++]);
    } else {
      out.add(fresh[f++]);
    }
  }
  return out;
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
