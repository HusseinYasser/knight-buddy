import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../learning/profile_buckets.dart';
import '../learning/profile_store.dart';
import '../models/parsed_game.dart';
import '../play/coach_level.dart';
import '../puzzles/puzzle_library.dart';
import '../puzzles/puzzle_progress_store.dart';
import '../services/chesscom_client.dart';

/// The last game the user opened, kept so Home can offer "Continue".
class SavedGame {
  const SavedGame({
    required this.white,
    required this.black,
    required this.result,
    required this.pgn,
    required this.bottomIsWhite,
    required this.savedAt,
    this.online = false,
    this.index = 0,
  });

  final String white;
  final String black;

  /// The PGN `Result` tag (`1-0`, `0-1`, `1/2-1/2` or `*`).
  final String result;
  final String pgn;

  /// Which side was at the bottom of the board when it was opened.
  final bool bottomIsWhite;
  final DateTime savedAt;

  /// True for games that came from chess.com, whose players have profiles.
  final bool online;

  /// The half-move that was on the board (0 = the start position). Saved on its
  /// own, since it changes with every step.
  final int index;

  Side get orientation => bottomIsWhite ? Side.white : Side.black;

  factory SavedGame.of(
    ParsedGame game, {
    required String pgn,
    required Side orientation,
    bool online = false,
    int index = 0,
    DateTime? now,
  }) => SavedGame(
    white: game.white,
    black: game.black,
    result: game.headers['Result'] ?? '*',
    pgn: pgn,
    bottomIsWhite: orientation == Side.white,
    savedAt: now ?? DateTime.now(),
    online: online,
    index: index,
  );

  SavedGame at(int index) => SavedGame(
    white: white,
    black: black,
    result: result,
    pgn: pgn,
    bottomIsWhite: bottomIsWhite,
    savedAt: savedAt,
    online: online,
    index: index,
  );

  Map<String, dynamic> toJson() => {
    'white': white,
    'black': black,
    'result': result,
    'pgn': pgn,
    'bottomIsWhite': bottomIsWhite,
    'savedAt': savedAt.millisecondsSinceEpoch,
    'online': online,
  };

  static SavedGame? fromJson(Object? json) {
    if (json is! Map) return null;
    final pgn = json['pgn'];
    final at = json['savedAt'];
    if (pgn is! String || at is! int) return null;
    return SavedGame(
      white: (json['white'] as String?) ?? 'White',
      black: (json['black'] as String?) ?? 'Black',
      result: (json['result'] as String?) ?? '*',
      pgn: pgn,
      bottomIsWhite: (json['bottomIsWhite'] as bool?) ?? true,
      savedAt: DateTime.fromMillisecondsSinceEpoch(at),
      online: (json['online'] as bool?) ?? false,
    );
  }
}

/// What the app remembers between launches: the chess.com username and the
/// last game. It also shares them between the tabs, which listen to it.
/// Storage failures are swallowed: the app still works, it just forgets.
class AppSession extends ChangeNotifier {
  AppSession({
    ChessComClient? client,
    ProfileStore? profile,
    PuzzleProgressStore? puzzles,
    PuzzleLibrary? library,
  }) : client = client ?? ChessComClient(),
       profile = profile ?? ProfileStore(),
       puzzles = puzzles ?? PuzzleProgressStore(),
       library = library ?? PuzzleLibrary();

  static const _userKey = 'chesscom-user';
  static const _gameKey = 'last-game';
  static const _placeKey = 'last-game-move';
  static const _rapidKey = 'rapid-rating';

  final ChessComClient client;

  /// What the user keeps getting wrong, built up as games are analysed.
  final ProfileStore profile;

  /// How the user is getting on with the puzzles.
  final PuzzleProgressStore puzzles;

  /// The themed puzzles (read the first time the Puzzles tab needs them).
  final PuzzleLibrary library;

  /// How strong the coach plays against the user.
  final CoachLevelStore coachLevel = CoachLevelStore();

  bool _loaded = false;
  int? _rapid;
  String? _username;
  SavedGame? _lastGame;

  /// False until the saved values have been read.
  bool get loaded => _loaded;

  /// The connected chess.com username, or null.
  String? get username => _username;
  SavedGame? get lastGame => _lastGame;

  /// The connected player's last known chess.com rapid rating, where the
  /// library puzzles start. Null until Home has seen it.
  int? get rapidRating => _rapid;

  /// Remembers [rating] (from the chess.com stats Home loads).
  Future<void> rememberRapid(int? rating) async {
    if (rating == null || rating == _rapid) return;
    _rapid = rating;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setInt(_rapidKey, rating);
    } on Object {
      // Kept for this session.
    }
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(_userKey);
      _username = (name == null || name.isEmpty) ? null : name;
      _rapid = prefs.getInt(_rapidKey);
      final raw = prefs.getString(_gameKey);
      if (raw != null) {
        _lastGame = SavedGame.fromJson(jsonDecode(raw));
        _lastGame = _lastGame?.at(prefs.getInt(_placeKey) ?? 0);
      }
    } on Object {
      // Start fresh.
    }
    await _openBuckets();
    _loaded = true;
    notifyListeners();
  }

  /// Moves old saved data to where it belongs, then shows the connected
  /// account's profile and puzzle progress (or the local ones with none).
  Future<void> _openBuckets() async {
    try {
      await ProfileMigration.run(
        await SharedPreferences.getInstance(),
        username: _username,
      );
    } on Object {
      // The data stays where it is; the stores still start.
    }
    await Future.wait([
      profile.switchTo(_username),
      puzzles.switchTo(_username),
      coachLevel.switchTo(_username),
    ]);
  }

  Future<void> setUsername(String? name) async {
    final clean = (name == null || name.trim().isEmpty) ? null : name.trim();
    if (clean == _username) return;
    // The old account's last game is not the next one's to continue. A pasted
    // game belongs to no account and stays.
    final forgetGame = _username != null && (_lastGame?.online ?? false);
    if (forgetGame) _lastGame = null;
    _username = clean;
    // Another account has another rating; Home reads it again.
    _rapid = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_rapidKey);
      if (forgetGame) {
        await prefs.remove(_gameKey);
        await prefs.remove(_placeKey);
      }
      if (clean == null) {
        await prefs.remove(_userKey);
      } else {
        await prefs.setString(_userKey, clean);
      }
    } on Object {
      // Applies for this session.
    }
    // Show the new account's own profile and puzzle progress (disconnecting
    // hides the account's data; it is kept, not deleted). Listeners hear about
    // the change only once the data matches, so nobody works on the new name
    // with the old account's profile.
    await _openBuckets();
    notifyListeners();
  }

  /// Checks that [name] is a real chess.com account and, if so, remembers it.
  /// Returns an error message to show, or null on success.
  Future<String?> connect(String name) async {
    try {
      final profile = await client.fetchProfile(name);
      await setUsername(profile.username.isEmpty ? name : profile.username);
      return null;
    } on ChessComException catch (e) {
      return e.message;
    }
  }

  Future<void> recordGame(SavedGame game) async {
    _lastGame = game;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_gameKey, jsonEncode(game.toJson()));
      await prefs.setInt(_placeKey, _lastGame?.index ?? 0);
    } on Object {
      // Applies for this session.
    }
  }

  /// Remembers that the last game is at half-move [index], to continue there.
  /// Nothing on the screen depends on it, so nobody is told.
  Future<void> rememberPlace(int index) async {
    final game = _lastGame;
    if (game == null) return;
    _lastGame = game.at(index);
    try {
      await (await SharedPreferences.getInstance()).setInt(_placeKey, index);
    } on Object {
      // Applies for this session.
    }
  }
}

/// Makes the [AppSession] available to every screen.
class SessionScope extends InheritedNotifier<AppSession> {
  const SessionScope({
    super.key,
    required AppSession session,
    required super.child,
  }) : super(notifier: session);

  static AppSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// Null when there is no scope (screens built on their own in tests).
  static AppSession? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()?.notifier;
}
