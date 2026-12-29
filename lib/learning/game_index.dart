import 'package:dartchess/dartchess.dart';

import '../models/chesscom_game.dart';
import '../models/parsed_game.dart';

/// The time classes the summaries cover (chess.com's `time_class` values).
const summaryTimeClasses = ['rapid', 'blitz', 'bullet'];

/// A light record of one game of the profile owner's, kept for **every** game
/// the catch-up fetched, analysed or not: enough for the results (wins,
/// losses, draws) without ever running the engine. Whether the game has also
/// been analysed is not stored here; it is read from the profile's analysed
/// games, so the two can never disagree.
class GameIndexEntry {
  const GameIndexEntry({
    required this.id,
    required this.endTime,
    required this.timeClass,
    required this.outcome,
    required this.color,
    this.opponent,
    this.opponentRating,
    this.ownRating,
  });

  /// The same id the profile uses for the game (the chess.com link).
  final String id;

  /// When the game ended (milliseconds since the epoch).
  final int endTime;

  /// `rapid`, `blitz`, `bullet`, `daily` or `other`.
  final String timeClass;

  /// How the game went for the owner.
  final GameOutcome outcome;

  /// The side the owner played.
  final Side color;
  final String? opponent;
  final int? opponentRating;
  final int? ownRating;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': endTime,
    'tc': timeClass,
    'r': outcome.name[0], // w, l, d
    'c': color == Side.white ? 'w' : 'b',
    if (opponent != null) 'o': opponent,
    if (opponentRating != null) 'or': opponentRating,
    if (ownRating != null) 'mr': ownRating,
  };

  static GameIndexEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return GameIndexEntry(
        id: json['id'] as String,
        endTime: json['at'] as int,
        timeClass: json['tc'] as String,
        outcome: switch (json['r']) {
          'w' => GameOutcome.win,
          'd' => GameOutcome.draw,
          _ => GameOutcome.loss,
        },
        color: json['c'] == 'w' ? Side.white : Side.black,
        opponent: json['o'] as String?,
        opponentRating: json['or'] as int?,
        ownRating: json['mr'] as int?,
      );
    } on Object {
      return null;
    }
  }

  /// The entry for [game] as played by [username], or null when they were not
  /// one of the players.
  ///
  /// [id] is the id the profile uses for the game ([gameIdFor]); the chess.com
  /// link when it is not given.
  static GameIndexEntry? fromChessCom(
    ChessComGame game,
    String username, {
    String? id,
  }) {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return null;
    final white = game.whiteName.toLowerCase() == name;
    final black = game.blackName.toLowerCase() == name;
    if (!white && !black) return null;
    final outcome = game.outcomeFor(username);
    if (outcome == null) return null; // aborted: nobody won or lost
    return GameIndexEntry(
      id: id ?? game.url,
      endTime: game.endTime.millisecondsSinceEpoch,
      timeClass: game.timeClass.isEmpty ? 'other' : game.timeClass,
      outcome: outcome,
      color: white ? Side.white : Side.black,
      opponent: white ? game.blackName : game.whiteName,
      opponentRating: white ? game.blackRating : game.whiteRating,
      ownRating: white ? game.whiteRating : game.blackRating,
    );
  }
}

/// The time class of [game] from its PGN `TimeControl` tag, the way chess.com
/// groups them (estimated length `base + 40 * increment` seconds: under 3
/// minutes bullet, under 10 blitz, longer rapid; `1/86400`-style daily).
/// Used only when the authoritative `time_class` is not at hand (a game opened
/// in the viewer); `other` when the tag is missing or unreadable.
String timeClassOf(ParsedGame game) =>
    timeClassFromControl(game.headers['TimeControl']);

String timeClassFromControl(String? control) {
  if (control == null || control.trim().isEmpty || control.trim() == '-') {
    return 'other';
  }
  if (RegExp(r'^1/\d+$').hasMatch(control.trim())) return 'daily';
  final parts = control.trim().split('+');
  final base = int.tryParse(parts.first);
  if (base == null) return 'other';
  final inc = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
  final estimate = base + 40 * inc;
  if (estimate < 180) return 'bullet';
  if (estimate < 600) return 'blitz';
  return 'rapid';
}

/// The outcome for [side] from a PGN `Result` tag, or null for an unfinished
/// or unreadable one.
GameOutcome? outcomeFromResult(String? result, Side side) {
  switch (result?.trim()) {
    case '1-0':
      return side == Side.white ? GameOutcome.win : GameOutcome.loss;
    case '0-1':
      return side == Side.black ? GameOutcome.win : GameOutcome.loss;
    case '1/2-1/2':
      return GameOutcome.draw;
    default:
      return null;
  }
}
