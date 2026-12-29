import 'package:dartchess/dartchess.dart';

import '../models/chesscom_game.dart' show GameOutcome;
import 'game_index.dart';
import 'game_profile.dart';
import 'profile_stats.dart';

/// Which games a summary covers. Applies to every section of the screen.
enum SummaryPeriod {
  last20('Last 20 games'),
  last30Days('Last 30 days'),
  all('All');

  const SummaryPeriod(this.label);
  final String label;
}

/// How the games of one colour went.
class OutcomeCounts {
  const OutcomeCounts({this.wins = 0, this.losses = 0, this.draws = 0});

  final int wins;
  final int losses;
  final int draws;

  int get games => wins + losses + draws;

  /// Shares in [0, 1] (0 when there are no games).
  double get winShare => games == 0 ? 0 : wins / games;
  double get lossShare => games == 0 ? 0 : losses / games;
  double get drawShare => games == 0 ? 0 : draws / games;
}

/// One analysed game's accuracy, as a point of the graph.
class AccuracyPoint {
  const AccuracyPoint({
    required this.gameId,
    required this.time,
    required this.accuracy,
    this.opponent,
    this.outcome,
  });

  final String gameId;

  /// Milliseconds since the epoch.
  final int time;
  final double accuracy;
  final String? opponent;
  final GameOutcome? outcome;
}

/// Everything the summary screen shows for one time class.
///
/// Two different bases, kept apart on purpose:
/// * the **results** cover every game of the class the app has seen
///   ([fetched]), analysed or not, because chess.com's game list already says
///   who won;
/// * the **move quality** and **accuracy** cover only the games the engine has
///   analysed ([analysed]), because that is the only way to get them.
class TimeClassSummary {
  const TimeClassSummary({
    required this.timeClass,
    required this.period,
    required this.fetched,
    required this.analysed,
    required this.results,
    required this.asWhite,
    required this.asBlack,
    required this.quality,
    required this.accuracy,
    required this.topTags,
    this.ratingNow,
  });

  final String timeClass;
  final SummaryPeriod period;

  /// Games of this class in the period (the basis of [results]).
  final int fetched;

  /// Of those, the ones that have been analysed with everything the summary
  /// needs (the basis of [quality] and [accuracy]).
  final int analysed;

  final OutcomeCounts results;
  final OutcomeCounts asWhite;
  final OutcomeCounts asBlack;
  final QualityCounts quality;
  final AccuracySummary accuracy;

  /// The most common patterns among the serious mistakes of those games.
  final List<TagCount> topTags;

  /// The rating after the newest game of the period, when the games say.
  final int? ratingNow;

  bool get hasResults => fetched > 0;
  bool get hasQuality => analysed > 0;

  /// Moves judged in the analysed games.
  int get movesJudged => quality.total;

  double perGame(int count) => analysed == 0 ? 0 : count / analysed;
}

class AccuracySummary {
  const AccuracySummary({
    required this.points,
    required this.average,
    required this.best,
    required this.worst,
  });

  /// Oldest game first.
  final List<AccuracyPoint> points;
  final double? average;
  final AccuracyPoint? best;
  final AccuracyPoint? worst;

  /// The graph needs at least this many games to say anything.
  static const minForGraph = 3;

  bool get enoughForGraph => points.length >= minForGraph;

  /// The average of each point and the up to [window]-1 before it.
  List<double> movingAverage({int window = 5}) {
    final out = <double>[];
    for (var i = 0; i < points.length; i++) {
      final from = i - window + 1 < 0 ? 0 : i - window + 1;
      var sum = 0.0;
      for (var j = from; j <= i; j++) {
        sum += points[j].accuracy;
      }
      out.add(sum / (i - from + 1));
    }
    return out;
  }
}

/// One game's result for the results section: from the index, or from an
/// analysed game that the index does not know (opened in the viewer).
class _Result {
  const _Result(this.id, this.time, this.outcome, this.color, this.rating);

  final String id;
  final int time;
  final GameOutcome outcome;
  final Side color;
  final int? rating;
}

/// Builds the summary of [timeClass] from the profile's [index] (every game
/// seen) and [analysed] games. Pure: [now] is for tests.
TimeClassSummary summarize({
  required List<GameIndexEntry> index,
  required List<GameProfile> analysed,
  required String timeClass,
  SummaryPeriod period = SummaryPeriod.last20,
  DateTime? now,
}) {
  // All games of the class, one per id (the index first, then analysed games
  // the index has not seen), newest first.
  final byId = <String, _Result>{};
  for (final e in index) {
    if (e.timeClass != timeClass) continue;
    byId[e.id] = _Result(e.id, e.endTime, e.outcome, e.color, e.ownRating);
  }
  for (final g in analysed) {
    if (g.timeClass != timeClass || g.outcome == null) continue;
    byId.putIfAbsent(
      g.id,
      () => _Result(g.id, g.playedAt, g.outcome!, g.color, g.ownRating),
    );
  }
  var games = byId.values.toList()..sort((a, b) => b.time.compareTo(a.time));

  switch (period) {
    case SummaryPeriod.last20:
      games = games.take(20).toList();
    case SummaryPeriod.last30Days:
      final cutoff = (now ?? DateTime.now())
          .subtract(const Duration(days: 30))
          .millisecondsSinceEpoch;
      games = games.where((g) => g.time >= cutoff).toList();
    case SummaryPeriod.all:
      break;
  }

  OutcomeCounts count(Iterable<_Result> rs) => OutcomeCounts(
    wins: rs.where((r) => r.outcome == GameOutcome.win).length,
    losses: rs.where((r) => r.outcome == GameOutcome.loss).length,
    draws: rs.where((r) => r.outcome == GameOutcome.draw).length,
  );

  // The analysed games of the same window, with the fields the summary needs.
  final window = {for (final g in games) g.id};
  final mine = [
    for (final g in analysed)
      if (window.contains(g.id) && g.timeClass == timeClass) g,
  ];
  // Records saved before the summaries have no time class or move counts:
  // they are left out here and counted by the store as waiting to be analysed
  // again.
  final complete = mine.where((g) => g.hasSummary).toList()
    ..sort((a, b) => a.playedAt.compareTo(b.playedAt));

  var quality = const QualityCounts();
  for (final g in complete) {
    quality += g.counts!;
  }

  // A game with no move to judge (or only opening moves) has no accuracy: it
  // counts in the results and the move counts, not on the graph.
  final points = [
    for (final g in complete)
      if (g.accuracy != null)
        AccuracyPoint(
          gameId: g.id,
          time: g.playedAt,
          accuracy: g.accuracy!,
          opponent: g.opponent,
          outcome: g.outcome,
        ),
  ];
  AccuracyPoint? best;
  AccuracyPoint? worst;
  var sum = 0.0;
  for (final p in points) {
    sum += p.accuracy;
    if (best == null || p.accuracy > best.accuracy) best = p;
    if (worst == null || p.accuracy < worst.accuracy) worst = p;
  }

  final stats = ProfileStats.compute(complete);

  return TimeClassSummary(
    timeClass: timeClass,
    period: period,
    fetched: games.length,
    analysed: complete.length,
    results: count(games),
    asWhite: count(games.where((g) => g.color == Side.white)),
    asBlack: count(games.where((g) => g.color == Side.black)),
    quality: quality,
    accuracy: AccuracySummary(
      points: points,
      average: points.isEmpty ? null : sum / points.length,
      best: best,
      worst: worst,
    ),
    topTags: stats.top(3),
    ratingNow: games.isEmpty ? null : games.first.rating,
  );
}
