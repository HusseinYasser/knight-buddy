import 'package:material_ui/material_ui.dart';

import '../../models/chesscom_game.dart';
import '../../models/chesscom_profile.dart';
import '../../models/chesscom_stats.dart';
import '../../services/chesscom_client.dart';

/// Where a piece of Home data is in its life.
enum LoadStatus { idle, loading, ready, failed }

class Loaded<T> {
  const Loaded(this.status, [this.value, this.error]);

  static const idle = Loaded<Never>(LoadStatus.idle);

  final LoadStatus status;
  final T? value;
  final String? error;

  bool get isLoading => status == LoadStatus.loading;
}

/// Loads the chess.com data Home shows (ratings, recent games, profile) for
/// the connected user, and ignores answers that arrive after the user changed.
class HomeController extends ChangeNotifier {
  HomeController(this.client, {this.onRapid});

  final ChessComClient client;

  /// Told the player's rapid rating whenever the stats load (the library
  /// puzzles start there).
  final void Function(int rating)? onRapid;

  String? _user;
  int _token = 0;
  bool _disposed = false;

  Loaded<ChessComStats> stats = Loaded.idle;
  Loaded<List<ChessComGame>> games = Loaded.idle;
  Loaded<ChessComProfile> profile = Loaded.idle;

  /// Loads data for [username] (null clears it). Does nothing when that user
  /// is already loaded, unless [force]. [notify] is false when called while
  /// the tree is building, where the new state is read straight away.
  void load(String? username, {bool force = false, bool notify = true}) {
    final name = username?.trim().toLowerCase();
    final key = (name == null || name.isEmpty) ? null : name;
    if (!force && key == _user) return;
    _user = key;
    final token = ++_token;
    if (key == null) {
      stats = Loaded.idle;
      games = Loaded.idle;
      profile = Loaded.idle;
    } else {
      stats = const Loaded(LoadStatus.loading);
      games = const Loaded(LoadStatus.loading);
      profile = const Loaded(LoadStatus.loading);
      _fetch(token, () => client.fetchStats(key), (v) {
        stats = v;
        final rapid = v.value?.rapid;
        if (rapid != null) onRapid?.call(rapid);
      });
      _fetch(token, () => client.fetchRecentGames(key), (v) => games = v);
      _fetch(token, () => client.fetchProfile(key), (v) => profile = v);
    }
    if (notify) notifyListeners();
  }

  void reload() => load(_user, force: true);

  Future<void> _fetch<T>(
    int token,
    Future<T> Function() call,
    void Function(Loaded<T>) store,
  ) async {
    Loaded<T> result;
    try {
      result = Loaded(LoadStatus.ready, await call());
    } on ChessComException catch (e) {
      result = Loaded(LoadStatus.failed, null, e.message);
    }
    if (_disposed || token != _token) return;
    store(result);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
