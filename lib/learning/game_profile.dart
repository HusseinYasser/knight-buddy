import 'package:dartchess/dartchess.dart';

import '../analysis/move_review.dart';
import '../analysis/opening_book.dart';
import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../models/chesscom_game.dart' show GameOutcome;
import '../models/parsed_game.dart';
import 'accuracy.dart';
import 'game_index.dart';
import '../coach/mistake_reason.dart';
import 'mistake_tag.dart';

/// One move of the user's that the engine flagged (inaccuracy or worse, or a
/// miss), with the pattern behind it. Plain data so the puzzle trainer can
/// replay it later from [fenBefore].
class FlaggedMove {
  const FlaggedMove({
    required this.gameId,
    required this.ply,
    required this.fenBefore,
    required this.playedUci,
    required this.evalLossCp,
    required this.winLoss,
    required this.quality,
    required this.isMiss,
    required this.tags,
    required this.phase,
    required this.color,
    required this.timestamp,
    this.bestUci,
    this.pv = const [],
    this.replyPv = const [],
    this.explained,
    this.evalBeforeCp,
    this.mateIn,
  });

  final String gameId;

  /// 1-based half-move number.
  final int ply;
  final String fenBefore;

  /// The number of the move, as written in the game.
  int get moveNumber =>
      int.tryParse(fenBefore.split(' ').last) ?? (ply + 1) ~/ 2;
  final String playedUci;
  final String? bestUci;

  /// The engine's line from [fenBefore], starting with [bestUci] (at most
  /// [maxPv] half-moves). Empty for records saved before puzzles existed.
  final List<String> pv;

  /// The engine's line after the move that was played, starting with the
  /// opponent's reply (at most [maxPv] half-moves).
  final List<String> replyPv;

  /// How the position stood before the move with best play, in centipawns
  /// from the user's side (clamped to +-1000, mates count as 1000). Null for
  /// records saved before puzzles existed.
  final int? evalBeforeCp;

  /// When the user had a forced mate before the move: in how many moves.
  final int? mateIn;

  /// Whether [reason] can point at something: worked out once, when the game
  /// is recorded. Null for records from before there were reasons.
  final bool? explained;

  /// Why the move was a mistake, in words. Null when it cannot be told: the
  /// record has no reply to the move, or is damaged.
  MistakeReason? get reason {
    final best = bestUci;
    if (replyPv.isEmpty && pv.isEmpty) return null;
    return MistakeReason.of(
      fenBefore: fenBefore,
      playedUci: playedUci,
      bestLine: pv.isNotEmpty ? pv : [?best],
      replyLine: replyPv,
      cpBefore: evalBeforeCp,
      cpAfter: evalBeforeCp == null ? null : evalBeforeCp! - evalLossCp,
      you: color,
    );
  }

  /// Longest engine line that is kept.
  static const maxPv = MistakeReason.maxLine;

  /// Centipawns lost versus the best move, from the user's side (mates count
  /// as 1000).
  final int evalLossCp;

  /// Winning chances lost, in [0, 1].
  final double winLoss;
  final MoveQuality quality;
  final bool isMiss;
  final List<MistakeTag> tags;
  final GamePhase phase;

  /// The side the user played.
  final Side color;

  /// When the game was played (milliseconds since the epoch).
  final int timestamp;

  /// A mistake, a blunder or a miss: the moves the profile is about. Plain
  /// inaccuracies are kept and counted, but are not "weak spots".
  bool get serious =>
      isMiss ||
      quality == MoveQuality.mistake ||
      quality == MoveQuality.blunder;

  /// The same move, with [explained] worked out.
  FlaggedMove withReason() => FlaggedMove(
    gameId: gameId,
    ply: ply,
    fenBefore: fenBefore,
    playedUci: playedUci,
    evalLossCp: evalLossCp,
    winLoss: winLoss,
    quality: quality,
    isMiss: isMiss,
    tags: tags,
    phase: phase,
    color: color,
    timestamp: timestamp,
    bestUci: bestUci,
    pv: pv,
    replyPv: replyPv,
    explained: reason?.concrete ?? false,
    evalBeforeCp: evalBeforeCp,
    mateIn: mateIn,
  );

  Map<String, Object?> toJson() => {
    'g': gameId,
    'p': ply,
    'f': fenBefore,
    'u': playedUci,
    'b': bestUci,
    if (pv.isNotEmpty) 'v': pv,
    if (replyPv.isNotEmpty) 'rv': replyPv,
    if (explained != null) 'y': explained,
    if (evalBeforeCp != null) 'e': evalBeforeCp,
    if (mateIn != null) 'm': mateIn,
    'l': evalLossCp,
    'w': double.parse(winLoss.toStringAsFixed(3)),
    'q': quality.name,
    'x': isMiss,
    't': [for (final t in tags) t.name],
    'h': phase.name,
    'c': color == Side.white ? 'w' : 'b',
    'at': timestamp,
  };

  /// Null if the record is damaged (it is then skipped, never fatal).
  static FlaggedMove? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      final quality = MoveQuality.values.byName(json['q'] as String);
      final phase = GamePhase.values.byName(json['h'] as String);
      return FlaggedMove(
        gameId: json['g'] as String,
        ply: json['p'] as int,
        fenBefore: json['f'] as String,
        playedUci: json['u'] as String,
        bestUci: json['b'] as String?,
        pv: [
          for (final m in (json['v'] as List? ?? const []).cast<String>()) m,
        ],
        replyPv: [
          for (final m in (json['rv'] as List? ?? const []).cast<String>()) m,
        ],
        explained: json['y'] as bool?,
        evalBeforeCp: json['e'] as int?,
        mateIn: json['m'] as int?,
        evalLossCp: json['l'] as int,
        winLoss: (json['w'] as num).toDouble(),
        quality: quality,
        isMiss: json['x'] as bool,
        tags: [
          for (final name in (json['t'] as List).cast<String>())
            ?MistakeTag.byName(name),
        ],
        phase: phase,
        color: json['c'] == 'w' ? Side.white : Side.black,
        timestamp: json['at'] as int,
      );
    } on Object {
      return null;
    }
  }
}

/// How many of the user's moves in a game fell in each class. The classes
/// add up to the moves judged; [miss] is counted on top (a missed
/// chance is also a mistake or a blunder, or an inaccuracy).
class QualityCounts {
  const QualityCounts({
    this.brilliant = 0,
    this.great = 0,
    this.best = 0,
    this.excellent = 0,
    this.good = 0,
    this.inaccuracy = 0,
    this.mistake = 0,
    this.blunder = 0,
    this.miss = 0,
    this.book = 0,
  });

  /// Counted apart from [best] and [excellent], which such a move also is.
  final int brilliant;
  final int great;
  final int best;
  final int excellent;
  final int good;
  final int inaccuracy;
  final int mistake;
  final int blunder;
  final int miss;

  /// Standard opening moves: shown, but not part of [total], [goodMoves] or
  /// the accuracy.
  final int book;

  /// "Good moves": the best move (or better), or one that lost under 5 points of winning
  /// chances.
  int get goodMoves => brilliant + great + best + excellent + good;
  int get total => goodMoves + inaccuracy + mistake + blunder;

  QualityCounts operator +(QualityCounts o) => QualityCounts(
    brilliant: brilliant + o.brilliant,
    great: great + o.great,
    best: best + o.best,
    excellent: excellent + o.excellent,
    good: good + o.good,
    inaccuracy: inaccuracy + o.inaccuracy,
    mistake: mistake + o.mistake,
    blunder: blunder + o.blunder,
    miss: miss + o.miss,
    book: book + o.book,
  );

  /// [special] is [MoveMark.great] or [MoveMark.brilliant] for such a move.
  QualityCounts add(
    MoveQuality quality, {
    required bool isMiss,
    MoveMark? special,
  }) => special != null
      ? this +
            QualityCounts(
              brilliant: special == MoveMark.brilliant ? 1 : 0,
              great: special == MoveMark.great ? 1 : 0,
            )
      : QualityCounts(
          brilliant: brilliant,
          great: great,
          best: best + (quality == MoveQuality.best ? 1 : 0),
          excellent: excellent + (quality == MoveQuality.excellent ? 1 : 0),
          good: good + (quality == MoveQuality.good ? 1 : 0),
          inaccuracy: inaccuracy + (quality == MoveQuality.inaccuracy ? 1 : 0),
          mistake: mistake + (quality == MoveQuality.mistake ? 1 : 0),
          blunder: blunder + (quality == MoveQuality.blunder ? 1 : 0),
          miss: miss + (isMiss ? 1 : 0),
          book: book + (quality == MoveQuality.book ? 1 : 0),
        );

  List<int> toJson() => [
    best,
    good,
    inaccuracy,
    mistake,
    blunder,
    miss,
    book,
    excellent,
    great,
    brilliant,
  ];

  /// Six numbers (saved before opening moves were told apart), seven (before
  /// excellent moves were), eight (before great and brilliant) or ten.
  static QualityCounts? fromJson(Object? json) {
    if (json is! List || json.length < 6 || json.length > 10) return null;
    try {
      final n = json.cast<int>();
      return QualityCounts(
        best: n[0],
        good: n[1],
        inaccuracy: n[2],
        mistake: n[3],
        blunder: n[4],
        miss: n[5],
        book: n.length > 6 ? n[6] : 0,
        excellent: n.length > 7 ? n[7] : 0,
        great: n.length > 8 ? n[8] : 0,
        brilliant: n.length > 9 ? n[9] : 0,
      );
    } on Object {
      return null;
    }
  }
}

/// What the profile remembers about one analysed game: how many of the user's
/// moves were judged, and the ones that were flagged.
///
/// Games saved before the summaries existed lack [accuracy], [counts],
/// [timeClass] and [outcome]: [needsReanalysis] is true for them, and the
/// catch-up analyses them again when it can.
class GameProfile {
  const GameProfile({
    required this.id,
    required this.color,
    required this.playedAt,
    required this.userMoves,
    required this.flagged,
    this.missedMates = const [],
    this.opponent,
    this.pgn,
    this.timeClass,
    this.outcome,
    this.accuracy,
    this.counts,
    this.ownRating,
    this.opponentRating,
    this.schema = currentSchema,
  });

  /// 1: before the summaries, 2: with accuracy and counts, 3: opening moves
  /// are told apart (and left out of the counts and the accuracy), 4: moves
  /// rated with the corrected limits (see `ReviewThresholds`; the old ones
  /// were twice as lenient), and excellent moves told apart, 5: "best" only
  /// for the engine's own move, and great and brilliant moves told apart, 6:
  /// with the engine's reply to each mistake, so it can be explained.
  static const currentSchema = 6;

  /// The schema this record was made with. A record made by the current code
  /// is final, even for a game with no move to judge.
  final int schema;

  final String id;
  final Side color;

  /// `rapid`, `blitz`, `bullet`, `daily` or `other`; null for older records.
  final String? timeClass;

  /// How the game ended for the user; null for older records (or a game
  /// whose result is unknown).
  final GameOutcome? outcome;

  /// The game's accuracy, 0..100 ("Accuracy (app estimate)", see
  /// [Accuracy]); null for older records.
  final double? accuracy;

  /// How the user's moves were rated; null for older records.
  final QualityCounts? counts;
  final int? ownRating;
  final int? opponentRating;

  /// Saved before the summaries (no move counts), or rated by older rules (see
  /// [currentSchema]): analysing it again brings it up to date. A record made by the
  /// current code never needs it, even when there was nothing to judge (no
  /// accuracy because the owner made no move, or only opening moves).
  bool get needsReanalysis => counts == null || schema < currentSchema;

  /// Has the move counts the summaries need (older records may lack them).
  bool get hasSummary => counts != null;

  /// The other player's name, when known.
  final String? opponent;

  /// The game as PGN text, kept only when it has a serious mistake or a missed mate, so a
  /// puzzle can open the game again. Null for records saved before puzzles.
  final String? pgn;

  /// When the game was played (milliseconds since the epoch).
  final int playedAt;

  /// The user's moves that were analysed in this game.
  final int userMoves;
  final List<FlaggedMove> flagged;

  /// Short forced mates the user missed with a move that was no error (the
  /// position stayed winning). Only for the puzzles: they are not mistakes,
  /// so no count, tag or trend includes them.
  final List<FlaggedMove> missedMates;

  /// The longest forced mate worth keeping in [missedMates].
  static const maxMissedMate = 3;

  Map<String, Object?> toJson() => {
    'id': id,
    'c': color == Side.white ? 'w' : 'b',
    'at': playedAt,
    'n': userMoves,
    if (opponent != null) 'o': opponent,
    if (pgn != null) 'pg': pgn,
    if (timeClass != null) 'tc': timeClass,
    if (outcome != null) 'r': outcome!.name[0],
    if (accuracy != null) 'ac': double.parse(accuracy!.toStringAsFixed(1)),
    if (counts != null) 'qc': counts!.toJson(),
    'sv': schema,
    if (ownRating != null) 'mr': ownRating,
    if (opponentRating != null) 'or': opponentRating,
    'm': [for (final m in flagged) m.toJson()],
    if (missedMates.isNotEmpty) 'mm': [for (final m in missedMates) m.toJson()],
  };

  static GameProfile? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return GameProfile(
        id: json['id'] as String,
        color: json['c'] == 'w' ? Side.white : Side.black,
        playedAt: json['at'] as int,
        userMoves: json['n'] as int,
        opponent: json['o'] as String?,
        pgn: json['pg'] as String?,
        timeClass: json['tc'] as String?,
        outcome: switch (json['r']) {
          'w' => GameOutcome.win,
          'l' => GameOutcome.loss,
          'd' => GameOutcome.draw,
          _ => null,
        },
        accuracy: (json['ac'] as num?)?.toDouble(),
        counts: QualityCounts.fromJson(json['qc']),
        // Records without a schema are from before the summaries (counts
        // missing) or from the summaries' first version.
        schema: json['sv'] as int? ?? (json['qc'] == null ? 1 : 2),
        ownRating: json['mr'] as int?,
        opponentRating: json['or'] as int?,
        flagged: [for (final m in json['m'] as List) ?FlaggedMove.fromJson(m)],
        missedMates: [
          if (json['mm'] case final List list)
            for (final m in list) ?FlaggedMove.fromJson(m),
        ],
      );
    } on Object {
      return null;
    }
  }
}

/// A stable id for [game], so analysing the same game twice never counts it
/// twice: the chess.com `Link` tag when there is one, otherwise a hash of the
/// players, the date and every move.
String gameIdFor(ParsedGame game) {
  final link = game.headers['Link'];
  if (link != null && link.trim().isNotEmpty) return link.trim();
  final text = [
    game.white,
    game.black,
    game.headers['Date'] ?? '',
    game.headers['UTCTime'] ?? game.headers['EndTime'] ?? '',
    for (final p in game.plies) p.san,
  ].join('|');
  return 'pgn:${_fnv(text, 0x811c9dc5)}${_fnv(text, 0x9747b28c)}';
}

/// Whether a game id ([gameIdFor]) is the link of a chess.com game.
bool isChessComLink(String id) {
  final host = Uri.tryParse(id)?.host ?? '';
  return host == 'chess.com' || host.endsWith('.chess.com');
}

/// FNV-1a over UTF-16 code units, 32 bits, as 8 hex digits. (Dart's own
/// String.hashCode differs from run to run, so it cannot be stored.)
String _fnv(String text, int seed) {
  var hash = seed & 0xffffffff;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// When [game] was played, from its PGN tags (chess.com writes `EndDate` and
/// `EndTime`, others `UTCDate` / `Date`); [fallback] if none can be read.
DateTime gamePlayedAt(ParsedGame game, {required DateTime fallback}) {
  DateTime? parse(String? date, String? time) {
    if (date == null) return null;
    final d = RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})$').firstMatch(date);
    if (d == null) return null;
    final t = RegExp(r'^(\d{2}):(\d{2}):(\d{2})$').firstMatch(time ?? '');
    return DateTime.utc(
      int.parse(d.group(1)!),
      int.parse(d.group(2)!),
      int.parse(d.group(3)!),
      t == null ? 12 : int.parse(t.group(1)!),
      t == null ? 0 : int.parse(t.group(2)!),
      t == null ? 0 : int.parse(t.group(3)!),
    );
  }

  final h = game.headers;
  return parse(h['EndDate'], h['EndTime']) ??
      parse(h['UTCDate'], h['UTCTime']) ??
      parse(h['Date'], null) ??
      fallback;
}

/// Which side is "the user" in [game]: the player whose name is [username]
/// (compared without regard to case), or null when [username] is not one of
/// the two players, or there is none. A game only goes into a profile when
/// this is not null (and it came from chess.com, not from pasted text).
Side? userSideFor(ParsedGame game, {String? username}) {
  final name = username?.trim().toLowerCase();
  if (name == null || name.isEmpty) return null;
  if (game.white.trim().toLowerCase() == name) return Side.white;
  if (game.black.trim().toLowerCase() == name) return Side.black;
  return null;
}

/// Builds the profile entry for [game] from a finished analysis: every move of
/// [user]'s that was judged, and the flagged ones with their tags.
GameProfile buildGameProfile({
  required ParsedGame game,
  required List<PositionEval?> evals,
  required Side user,
  String? id,
  DateTime? now,
  String? timeClass,
  GameOutcome? outcome,
  int? ownRating,
  int? opponentRating,
  OpeningBook? book,
}) {
  final gameId = id ?? gameIdFor(game);
  final playedAt = gamePlayedAt(
    game,
    fallback: now ?? DateTime.now(),
  ).millisecondsSinceEpoch;

  var judged = 0;
  var counts = const QualityCounts();
  final flagged = <FlaggedMove>[];
  final missedMates = <FlaggedMove>[];
  // The user's opening moves: shown, but not counted in the accuracy.
  final bookPlies = <int>{};
  for (var ply = 1; ply <= game.plies.length; ply++) {
    final mover = game.moverOf(ply);
    if (mover != user) continue;
    final review = reviewMove(ply: ply, game: game, evals: evals, book: book);
    final context = review == null
        ? null
        : MoveContext.fromAnalysis(
            game: game,
            evals: evals,
            ply: ply,
            review: review,
          );
    if (review == null || context == null) continue;
    judged++;
    counts = counts.add(
      review.quality,
      isMiss: review.isMiss,
      special: review.special?.mark,
    );
    if (review.isBook) bookPlies.add(ply);

    final isFlagged =
        review.isMiss ||
        review.quality == MoveQuality.inaccuracy ||
        review.quality == MoveQuality.mistake ||
        review.quality == MoveQuality.blunder;
    final before = evals[ply - 1]!;
    final mateBefore = mateInFor(before.score, mover);
    final missedMate =
        !isFlagged &&
        mateBefore != null &&
        mateBefore <= GameProfile.maxMissedMate &&
        !_mates(context.scoreAfter, mover);
    if (!isFlagged && !missedMate) continue;

    final tags = missedMate
        ? const [MistakeTag.missedMate]
        : tagMistake(context);
    final bestUci = context.bestUci;
    final line = before.lines.isEmpty
        ? const <String>[]
        : before.lines.first.pv;
    final (cpBefore, _) = scoreForSide(before.score, mover);
    final move = FlaggedMove(
      gameId: gameId,
      ply: ply,
      fenBefore: context.fenBefore,
      playedUci: context.playedUci,
      bestUci: bestUci,
      pv: bestUci != null && line.isNotEmpty && line.first == bestUci
          ? line.take(FlaggedMove.maxPv).toList()
          : const [],
      replyPv: [...?evals[ply]?.lines.firstOrNull?.pv.take(FlaggedMove.maxPv)],
      evalBeforeCp: cpBefore,
      mateIn: mateBefore,
      evalLossCp: centipawnLoss(context.scoreBefore, context.scoreAfter, mover),
      winLoss: review.winLoss,
      quality: review.quality,
      isMiss: review.isMiss,
      tags: tags.isEmpty ? const [MistakeTag.other] : tags,
      phase: gamePhaseOfFen(context.fenBefore, ply),
      color: user,
      timestamp: playedAt,
    );
    (missedMate ? missedMates : flagged).add(
      move.serious ? move.withReason() : move,
    );
  }

  return GameProfile(
    id: gameId,
    color: user,
    playedAt: playedAt,
    userMoves: judged,
    flagged: flagged,
    missedMates: missedMates,
    opponent: user == Side.white ? game.black : game.white,
    pgn:
        missedMates.isNotEmpty ||
            flagged.any(
              (m) => m.serious || m.tags.contains(MistakeTag.missedMate),
            )
        ? game.toPgn()
        : null,
    timeClass: timeClass ?? timeClassOf(game),
    outcome: outcome ?? outcomeFromResult(game.headers['Result'], user),
    accuracy: Accuracy.game(
      evals,
      user,
      skipPlies: bookPlies,
      first: game.moverOf(1),
    ),
    counts: counts,
    ownRating:
        ownRating ?? (user == Side.white ? game.whiteRating : game.blackRating),
    opponentRating:
        opponentRating ??
        (user == Side.white ? game.blackRating : game.whiteRating),
  );
}

/// Whether [score] is a forced mate for [side], or [side] has just mated.
bool _mates(Score score, Side side) =>
    mateInFor(score, side) != null || (score.mate == 0 && score.winner == side);

/// [score] for [side]: centipawns clamped to +-1000 (a mate counts as 1000),
/// and, when [side] has a forced mate, in how many moves.
(int, int?) scoreForSide(Score score, Side side) {
  final sign = side == Side.white ? 1 : -1;
  if (score.mate != null) {
    final whiteWins = score.mate == 0
        ? score.winner == Side.white
        : score.mate! > 0;
    final sideWins = whiteWins == (side == Side.white);
    final n = score.mate == 0 ? 0 : score.mate!.abs();
    return (sideWins ? 1000 : -1000, sideWins && n > 0 ? n : null);
  }
  return ((score.cp! * sign).clamp(-1000, 1000), null);
}
