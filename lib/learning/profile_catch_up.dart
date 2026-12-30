import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';

import '../analysis/game_analysis_controller.dart';
import '../engine/engine_session.dart';
import '../analysis/analysis_cache.dart';
import '../engine/engine_gate.dart';
import '../engine/uci_engine.dart';
import '../models/chesscom_game.dart';
import '../models/parsed_game.dart';
import '../services/chesscom_client.dart';
import 'game_index.dart';
import 'game_profile.dart';
import 'background_budget.dart';
import 'profile_store.dart';

enum CatchUpStatus { idle, fetching, running, done, failed, cancelled }

/// One game the catch-up has to analyse: a new one, or one saved before the
/// summaries existed that is analysed again to fill in its accuracy.
class _Job {
  const _Job(this.game, this.parsed, this.id, {required this.redo});

  final ChessComGame game;
  final ParsedGame parsed;
  final String id;
  final bool redo;

  /// When it was played, as the profile will record it.
  int get playedAt =>
      gamePlayedAt(parsed, fallback: game.endTime).millisecondsSinceEpoch;
}

/// Keeps the profile up to date with the connected account's chess.com games.
///
/// [start] fetches the recent games (newest first), skips the ones already in
/// the profile, and analyses the newest [maxGames] of the rest with the same
/// engine pipeline the game viewer uses, one after another. The games it does
/// not get to stay pending and are taken on the next run, so a long absence
/// is caught up over a few openings of the app.
///
/// It is meant to run in the background:
/// * it uses the engine only when the [gate] allows, and a game being opened
///   in the viewer takes the engine from it (the game it was on is redone
///   afterwards, never half counted);
/// * [pause] and [resume] follow the app going to the background and back;
/// * [startOver] ends a run that belongs to the account that was
///   connected, so one account's games never land in another's profile.
class ProfileCatchUp extends ChangeNotifier {
  ProfileCatchUp({
    required this.client,
    required this.store,
    required Future<UciEngine> Function() startEngine,
    required this.username,
    EngineGate? gate,
    this.cache,
    this.maxGames = 30,
    this.batchSize = 5,
    this.budget,
    this.depth = 14,
    this.minGap = const Duration(minutes: 5),
    this.retryDelay = const Duration(milliseconds: 800),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final g = gate ?? EngineGate();
    _startEngine = g.wrap(startEngine, background: true, onPreempt: _interrupt);
  }

  final ChessComClient client;
  final ProfileStore store;

  /// Finished analyses are kept here, so the viewer opens these games at once
  /// and a game seen before needs no engine.
  final AnalysisCache? cache;

  /// The connected chess.com username, read when a run starts.
  final String? Function() username;

  /// How many of the newest games are analysed without being asked, and how
  /// many games a run takes that the user asked for with the button.
  final int maxGames;

  /// A run the user did not ask for stops after this many games, to go easy on
  /// the phone. The rest is [pending], for the next run.
  final int batchSize;

  /// What runs the user did not ask for may still do today; null for no limit.
  final BackgroundBudget? budget;
  final int depth;

  /// A run that is not forced does nothing if the last one ended less than
  /// this long ago.
  final Duration minGap;

  /// A game that fails to analyse (typically the engine could not start yet)
  /// is tried again this many times, this long apart, before the run gives up.
  final Duration retryDelay;
  static const _attempts = 4;
  final DateTime Function() _clock;
  late final Future<UciEngine> Function() _startEngine;

  CatchUpStatus _status = CatchUpStatus.idle;
  String? _error;
  int _done = 0;
  int _total = 0;
  int _pending = 0;
  int _more = 0;
  bool _restToday = false;
  bool _askedNext = false;
  int _redoing = 0;
  bool _asked = false;
  bool _paused = false;
  bool _disposed = false;

  /// Identifies the run in progress; a new token (or null) ends the old run.
  Object? _token;
  Completer<void>? _current;
  Completer<void>? _resume;
  DateTime? _lastEnd;
  String? _lastUser;

  /// Whose run is in progress.
  String? _runUser;

  CatchUpStatus get status => _status;

  /// A user-facing message when [status] is [CatchUpStatus.failed].
  String? get error => _error;

  /// Games analysed so far in this run, and how many there are to do.
  int get done => _done;
  int get total => _total;

  /// Games found that this run left for the next one (past [batchSize], or [maxGames] when asked).
  int get pending => _pending;

  /// Whether another run on its own would have something to do today.
  bool get hasNextBatch => _pending > 0 && !_restToday;

  /// Games fetched that are not in the profile yet, recent or older: what the
  /// button in the profile still can do.
  int get moreGames => _more;

  /// How many of the games of this run are older ones being analysed again
  /// (for the summaries), not new ones.
  int get reanalysing => _redoing;

  /// True when the user started this run with a button (the profile screen).
  /// Only then are its progress and its outcome shown; every other run is
  /// silent, also when it fails: the next one simply tries again.
  bool get isAsked => _asked;

  bool get isPaused => _paused;

  bool get isBusy =>
      _status == CatchUpStatus.fetching || _status == CatchUpStatus.running;

  /// Starts a run for the connected account. Does nothing with no account,
  /// while a run is already going, or (unless [force]) right after one ended.
  ///
  /// A run that was [asked] for takes the newest games that are not in the
  /// profile, and after those the older ones, [maxGames] at a time.
  Future<void> start({bool force = false, bool asked = false}) =>
      _begin(force: force || asked, asked: asked);

  Future<void> _begin({bool force = false, bool asked = false}) async {
    final user = username();
    if (asked && isBusy && !_asked && !_disposed) {
      // A silent run is already at it: from now on the user follows it, and
      // gets a full run after it.
      _asked = _askedNext = true;
      notifyListeners();
    }
    if (user == null || user.trim().isEmpty || isBusy || _disposed) return;
    final last = _lastEnd;
    if (!force &&
        last != null &&
        _lastUser == user.toLowerCase() &&
        _clock().difference(last) < minGap) {
      return;
    }
    final token = Object();
    _token = token;
    _runUser = user;
    _asked = asked;
    _error = null;
    _done = 0;
    _total = 0;
    _pending = 0;
    _redoing = 0;
    _restToday = false;
    _askedNext = false;
    _set(CatchUpStatus.fetching);
    try {
      await _run(user, token);
    } finally {
      if (identical(_token, token)) _ended();
    }
    if (_askedNext && _status == CatchUpStatus.done) {
      await _begin(force: true, asked: true);
    }
  }

  void _ended() {
    _token = null;
    _lastEnd = _clock();
    _lastUser = _runUser?.toLowerCase();
  }

  bool _alive(Object token) => !_disposed && identical(_token, token);

  Future<void> _run(String user, Object token) async {
    final List<ChessComGame> recent;
    try {
      await store.load();
      recent = await client.fetchRecentGames(user);
    } on ChessComException catch (e) {
      if (!_alive(token)) return;
      _error = e.message;
      return _set(CatchUpStatus.failed);
    } on Object {
      if (!_alive(token)) return;
      _error = "Couldn't check for new games.";
      return _set(CatchUpStatus.failed);
    }
    if (!_alive(token)) return;

    // Every game of the owner's goes into the light index (for the results),
    // analysed or not; then the games to analyse: the new ones, newest first,
    // and after them the older records that still lack their accuracy.
    final entries = <GameIndexEntry>[];
    final fresh = <_Job>[];
    final redo = <_Job>[];
    // The user's games, newest first: the first [maxGames] of them are the
    // recent ones that are analysed on their own.
    final owned = <String>[];
    // Reading hundreds of games takes a while: let the screen breathe.
    final slice = Stopwatch()..start();
    for (final g in recent) {
      if (slice.elapsedMilliseconds > 8) {
        await Future<void>.delayed(Duration.zero);
        if (!_alive(token)) return;
        slice.reset();
      }
      final ParsedGame parsed;
      try {
        parsed = ParsedGame.fromPgn(g.pgn);
      } on FormatException {
        continue;
      }
      if (userSideFor(parsed, username: user) == null) continue;
      final id = gameIdFor(parsed);
      final entry = GameIndexEntry.fromChessCom(g, user, id: id);
      if (entry != null) entries.add(entry);
      owned.add(id);
      if (!store.contains(id)) {
        fresh.add(_Job(g, parsed, id, redo: false));
      } else if (store.needsReanalysis(id)) {
        redo.add(_Job(g, parsed, id, redo: true));
      }
    }
    await store.recordIndex(entries, owner: user);
    if (!_alive(token)) return;

    // Records whose analysis is still saved are brought up to date at once:
    // that takes no engine, so no battery to speak of.
    for (final j in redo.toList()) {
      final evals = await settledAnalysis(cache, j.parsed, depth);
      if (!_alive(token)) return;
      if (evals == null) continue;
      await _record(j, evals, user);
      if (!_alive(token)) return;
      redo.remove(j);
    }

    final recentIds = owned.take(maxGames).toSet();
    final newer = [
      for (final j in fresh)
        if (recentIds.contains(j.id)) j,
    ];
    final olderJobs = _thatFit([
      for (final j in fresh)
        if (!recentIds.contains(j.id)) j,
    ], newer);
    // Records that only need an update come last when the user asked: they are
    // after more games.
    final asked = _asked;
    final todo = asked
        ? [...newer, ...olderJobs, ...redo]
        : [...newer, ...redo];
    var limit = maxGames;
    if (!asked) {
      limit = math.min(batchSize, maxGames);
      final b = budget;
      if (b != null) {
        final left = await b.left();
        _restToday = left == 0;
        limit = math.min(limit, await b.batteryOk() ? left : 0);
        if (!_alive(token)) return;
      }
    }
    final batch = todo.take(limit).toList();
    _pending = [...newer, ...redo].where((j) => !batch.contains(j)).length;
    _more = newer.length + olderJobs.length;
    _total = batch.length;
    _redoing = batch.where((j) => j.redo).length;
    _set(CatchUpStatus.running);

    for (final (i, job) in batch.indexed) {
      if (!_alive(token)) return;
      final b = asked ? null : budget;
      if (b != null && i > 0 && !await b.batteryOk()) {
        _pending += batch.length - i;
        break;
      }
      final parsed = job.parsed;
      final evals = await _analyse(parsed, token);
      if (evals == null) return; // cancelled, or failed (already reported)
      if (!_alive(token)) return;
      await _record(job, evals, user);
      if (b != null) {
        await b.spend();
        _restToday = await b.left() == 0;
        if (!_alive(token)) return;
      }
      if (!job.redo) _more--;
      _done++;
      if (!_disposed) notifyListeners();
    }
    if (_alive(token)) _set(CatchUpStatus.done);
  }

  Future<void> _record(_Job job, List<PositionEval?> evals, String user) async {
    final side = userSideFor(job.parsed, username: user);
    if (side == null) return;
    final g = job.game;
    await store.record(
      buildGameProfile(
        game: job.parsed,
        evals: evals,
        user: side,
        now: g.endTime,
        // chess.com's own word for the time class and result.
        timeClass: g.timeClass.isEmpty ? null : g.timeClass,
        outcome: g.outcomeFor(user),
        ownRating: side == Side.white ? g.whiteRating : g.blackRating,
        opponentRating: side == Side.white ? g.blackRating : g.whiteRating,
      ),
      owner: user,
    );
  }

  /// Those of the [older] games that the profile has room for next to what it
  /// holds and the [newer] ones. It keeps only its newest games: analysing one
  /// that is older than all of those would be for nothing, every time.
  List<_Job> _thatFit(List<_Job> older, List<_Job> newer) {
    final times = [
      for (final g in store.games) g.playedAt,
      for (final j in [...newer, ...older]) j.playedAt,
    ]..sort((a, b) => b.compareTo(a));
    if (times.length <= store.maxGames) return older;
    final oldestKept = times[store.maxGames - 1];
    return [
      for (final j in older)
        if (j.playedAt >= oldestKept) j,
    ];
  }

  /// Analyses [game], redoing it from the start whenever it is interrupted
  /// (the viewer needs the engine, or the app went to the background).
  /// Returns null when the run ended instead.
  Future<List<PositionEval?>?> _analyse(ParsedGame game, Object token) async {
    var failures = 0;
    while (_alive(token)) {
      while (_paused && _alive(token)) {
        _resume ??= Completer<void>();
        await _resume!.future;
      }
      if (!_alive(token)) return null;

      final analysis = GameAnalysisController(
        game: game,
        startEngine: _startEngine,
        depth: depth,
        cache: cache,
      );
      final interrupt = _current = Completer<void>();
      final finished = Completer<void>();
      void check() {
        final s = analysis.status;
        if (((s == AnalysisStatus.done && analysis.isSettled) ||
                s == AnalysisStatus.failed) &&
            !finished.isCompleted) {
          finished.complete();
        }
      }

      analysis.addListener(check);
      try {
        analysis.start().then<void>(
          (_) {},
          onError: (Object e) {
            if (!finished.isCompleted) finished.completeError(e);
          },
        );
        await Future.any([finished.future, interrupt.future]);
        if (!_alive(token)) return null;
        if (!finished.isCompleted) continue; // interrupted: do it again
        if (analysis.status == AnalysisStatus.failed) {
          if (++failures < _attempts) {
            await Future<void>.delayed(retryDelay);
            continue; // a hiccup (engine still shutting down): try again
          }
          _error = analysis.error ?? 'The engine could not analyse a game.';
          _set(CatchUpStatus.failed);
          return null;
        }
        return analysis.evals;
      } on Object {
        if (!_alive(token)) return null;
        _error = 'Could not analyse one of the games.';
        _set(CatchUpStatus.failed);
        return null;
      } finally {
        analysis.removeListener(check);
        _current = null;
        analysis.dispose();
      }
    }
    return null;
  }

  /// Cuts the game in progress short (the engine is wanted elsewhere, or the
  /// app left the foreground); [_analyse] then starts it again.
  void _interrupt() {
    final c = _current;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// The app left the foreground: stop using the engine until [resume].
  void pause() {
    if (_paused) return;
    _paused = true;
    _interrupt();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    final r = _resume;
    _resume = null;
    if (r != null && !r.isCompleted) r.complete();
  }

  /// Ends the run in progress. Games finished so far stay in the profile.
  void cancel() {
    if (_token == null) return;
    _ended();
    _interrupt();
    final r = _resume;
    _resume = null;
    if (r != null && !r.isCompleted) r.complete();
    _set(CatchUpStatus.cancelled);
  }

  /// A different account was connected (or none): the run in progress was for
  /// the old one, so it ends, and the next run starts from scratch.
  void startOver() {
    _more = 0;
    _pending = 0;
    _asked = false;
    _askedNext = false;
    if (_token != null) {
      cancel();
    }
    _lastEnd = null;
    _lastUser = null;
    if (_status != CatchUpStatus.idle) _set(CatchUpStatus.idle);
  }

  /// The user reset the profile: the run in progress ends, and the reset counts
  /// as a run that just ended. Otherwise a glance at another app would be
  /// enough to fill the profile again.
  void profileReset() {
    startOver();
    _lastEnd = _clock();
    _lastUser = username()?.toLowerCase();
  }

  void _set(CatchUpStatus s) {
    _status = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _token = null;
    _interrupt();
    final r = _resume;
    _resume = null;
    if (r != null && !r.isCompleted) r.complete();
    super.dispose();
  }
}
