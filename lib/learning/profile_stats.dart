import '../analysis/move_review.dart';
import 'game_profile.dart';
import 'mistake_tag.dart';

/// How often one pattern showed up among the user's serious mistakes.
class TagCount {
  const TagCount(this.tag, this.count, this.share);

  final MistakeTag tag;
  final int count;

  /// [count] over all serious mistakes, in [0, 1]. A move can carry two tags,
  /// so the shares of all tags can add up to more than 1.
  final double share;
}

class PhaseCount {
  const PhaseCount(this.phase, this.count, this.share);

  final GamePhase phase;
  final int count;

  /// [count] over all serious mistakes, in [0, 1]; the phases add up to 1.
  final double share;
}

/// Serious mistakes per game: the last week against the games before it.
class Trend {
  const Trend({
    required this.recentPerGame,
    required this.earlierPerGame,
    required this.recentGames,
    required this.earlierGames,
  });

  final double recentPerGame;
  final double earlierPerGame;
  final int recentGames;
  final int earlierGames;

  /// Fewer serious mistakes per game than before, by at least a tenth.
  bool get improving =>
      recentPerGame < earlierPerGame && recentPerGame <= earlierPerGame * 0.9;
  bool get slipping =>
      recentPerGame > earlierPerGame && recentPerGame >= earlierPerGame * 1.1;
}

/// Plain counts over the user's analysed games. No AI, no guessing.
class ProfileStats {
  const ProfileStats({
    required this.games,
    required this.userMoves,
    required this.flaggedMoves,
    required this.seriousMoves,
    required this.byQuality,
    required this.tags,
    required this.phases,
    required this.trend,
  });

  /// Games and the user's moves that were judged in them.
  final int games;
  final int userMoves;

  /// Every flagged move (inaccuracies too), and the serious ones among them
  /// (mistakes, blunders and misses), which the tag and phase counts cover.
  final int flaggedMoves;
  final int seriousMoves;

  /// Flagged moves per quality (inaccuracy, mistake, blunder).
  final Map<MoveQuality, int> byQuality;

  /// Every tag seen, most common first.
  final List<TagCount> tags;
  final List<PhaseCount> phases;

  /// Null until there are at least [minTrendGames] games on each side.
  final Trend? trend;

  static const minTrendGames = 3;

  bool get isEmpty => games == 0;

  /// The [n] most common patterns, leaving out [MistakeTag.other] (which is
  /// "none of the above", not a weak spot) unless nothing else was found.
  List<TagCount> top(int n) {
    final named = tags.where((t) => t.tag != MistakeTag.other).toList();
    return (named.isEmpty ? tags : named).take(n).toList();
  }

  /// Counts over [all] (any order). With [lastGames], only the newest that
  /// many games. [now] is for tests.
  static ProfileStats compute(
    List<GameProfile> all, {
    int? lastGames,
    DateTime? now,
  }) {
    final sorted = [...all]..sort((a, b) => b.playedAt.compareTo(a.playedAt));
    final games = lastGames == null ? sorted : sorted.take(lastGames).toList();

    final serious = <FlaggedMove>[];
    final byQuality = <MoveQuality, int>{};
    var flagged = 0;
    var userMoves = 0;
    for (final g in games) {
      userMoves += g.userMoves;
      for (final m in g.flagged) {
        flagged++;
        byQuality[m.quality] = (byQuality[m.quality] ?? 0) + 1;
        if (m.serious) serious.add(m);
      }
    }

    final tagCounts = <MistakeTag, int>{};
    final phaseCounts = <GamePhase, int>{};
    for (final m in serious) {
      for (final t in m.tags) {
        tagCounts[t] = (tagCounts[t] ?? 0) + 1;
      }
      phaseCounts[m.phase] = (phaseCounts[m.phase] ?? 0) + 1;
    }
    final total = serious.length;
    final tags = [
      for (final e in tagCounts.entries)
        TagCount(e.key, e.value, e.value / total),
    ]..sort(_byCountThenName);
    final phases = [
      for (final p in GamePhase.values)
        PhaseCount(
          p,
          phaseCounts[p] ?? 0,
          total == 0 ? 0 : (phaseCounts[p] ?? 0) / total,
        ),
    ];

    return ProfileStats(
      games: games.length,
      userMoves: userMoves,
      flaggedMoves: flagged,
      seriousMoves: total,
      byQuality: byQuality,
      tags: tags,
      phases: phases,
      trend: _trend(games, now ?? DateTime.now()),
    );
  }

  static int _byCountThenName(TagCount a, TagCount b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0 ? byCount : a.tag.index.compareTo(b.tag.index);
  }

  static Trend? _trend(List<GameProfile> games, DateTime now) {
    final cutoff = now.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    final recent = games.where((g) => g.playedAt >= cutoff).toList();
    final earlier = games.where((g) => g.playedAt < cutoff).toList();
    if (recent.length < minTrendGames || earlier.length < minTrendGames) {
      return null;
    }
    double perGame(List<GameProfile> list) =>
        list.fold<int>(
          0,
          (n, g) => n + g.flagged.where((m) => m.serious).length,
        ) /
        list.length;
    return Trend(
      recentPerGame: perGame(recent),
      earlierPerGame: perGame(earlier),
      recentGames: recent.length,
      earlierGames: earlier.length,
    );
  }
}
