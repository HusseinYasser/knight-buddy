import 'package:flutter/foundation.dart';

import '../engine/engine_session.dart';
import '../engine/uci_engine.dart';
import '../models/parsed_game.dart';
import 'analysis_cache.dart';
import 'move_review.dart';
import 'special_moves.dart';

enum AnalysisStatus { idle, running, done, failed }

/// Runs the engine over every position of a game, one after another, and
/// notifies listeners as each result arrives so the UI can fill in live.
///
/// `evals[0]` is the starting position, `evals[n]` the position after ply n.
class GameAnalysisController extends ChangeNotifier {
  GameAnalysisController({
    required this.game,
    required this.startEngine,
    this.depth = 14,
    this.cache,
  }) : evals = List.filled(game.plies.length + 1, null);

  final ParsedGame game;
  final Future<UciEngine> Function() startEngine;
  final int depth;

  /// Where finished analyses are kept. A game found there is not analysed
  /// again: the engine is not even started (unless second looks are missing).
  final AnalysisCache? cache;

  final List<PositionEval?> evals;

  /// `reviews[n]` judges the move that led to position `n` (so index 0 is
  /// always null). Filled in as soon as both positions around a move are
  /// analyzed.
  late final List<MoveReview?> reviews = List.filled(evals.length, null);

  AnalysisStatus _status = AnalysisStatus.idle;
  bool _started = false;
  bool _settled = false;
  String? _error;
  EngineSession? _session;
  bool _disposed = false;

  AnalysisStatus get status => _status;

  /// True once the verdicts are final. Usually with [AnalysisStatus.done]; an
  /// analysis saved before great and brilliant moves existed is shown at once
  /// and settles after the engine had its second look at a few positions.
  bool get isSettled => _settled;

  /// A user-facing message when [status] is [AnalysisStatus.failed].
  String? get error => _error;

  int get completed => evals.where((e) => e != null).length;
  int get total => evals.length;
  double get progress => completed / total;

  /// FENs to evaluate, in game order.
  List<String> get _fens => [
    game.startFen,
    for (final p in game.plies) p.fenAfter,
  ];

  Future<void> _work = Future.value();

  /// Starts the analysis. Does nothing if it is already running or finished.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    // Look in the cache first, without showing progress: a hit goes straight
    // from idle to done.
    if (await _fromCache()) return;
    if (_disposed) return;
    await (_work = _analyse());
  }

  /// Goes on after a failure, from the first position that is still missing.
  Future<void> retry() async {
    if (_status != AnalysisStatus.failed || _disposed) return;
    _error = null;
    _set(AnalysisStatus.running);
    await _work; // the engine that failed is gone first
    if (_disposed) return;
    await (_work = _analyse());
  }

  Future<void> _analyse() async {
    if (_status != AnalysisStatus.running) _set(AnalysisStatus.running);
    try {
      final session = await EngineSession.start(await startEngine());
      if (_disposed) {
        await session.dispose();
        return;
      }
      _session = session;
      await session.newGame();

      final fens = _fens;
      for (var i = 0; i < fens.length; i++) {
        if (_disposed) return;
        if (evals[i] == null) {
          final result = await session.evaluate(fens[i], depth: depth);
          if (_disposed) return;
          evals[i] = result;
        }
        if (i >= 1) {
          reviews[i] = reviewMove(ply: i, game: game, evals: evals);
          // Right after the first search the engine still remembers most of
          // the position, so this is cheap.
          if (_wantsSecondLook(i)) await _lookAgain(session, i);
          if (_disposed) return;
        }
        notifyListeners();
      }
      _settled = true;
      _set(AnalysisStatus.done);
      _toCache();
    } on EngineException catch (e) {
      if (_disposed) return;
      _error = e.message;
      _set(AnalysisStatus.failed);
    } on Object {
      if (_disposed) return;
      _error = 'The engine stopped working.';
      _set(AnalysisStatus.failed);
    } finally {
      // Give the engine back as soon as the work is done: the app has one
      // engine, and exploring a line or a puzzle needs it next.
      final session = _session;
      _session = null;
      await session?.dispose();
    }
  }

  /// Fills in a saved analysis. True when there was one (or the controller
  /// was disposed while looking, so there is nothing more to do).
  Future<bool> _fromCache() async {
    final c = cache;
    if (c == null) return false;
    final List<PositionEval?>? saved;
    try {
      saved = await c.load(game, depth);
    } on Object {
      return false; // a cache that fails is no cache
    }
    if (_disposed) return true;
    if (saved == null || saved.length != evals.length) return false;
    for (var i = 0; i < saved.length; i++) {
      evals[i] = saved[i];
    }
    for (var i = 1; i < evals.length; i++) {
      reviews[i] = reviewMove(ply: i, game: game, evals: evals);
    }
    final missing = [
      for (var i = 1; i < evals.length; i++)
        if (_wantsSecondLook(i)) i,
    ];
    _settled = missing.isEmpty;
    _set(AnalysisStatus.done);
    if (missing.isNotEmpty) await _settle(missing);
    return true;
  }

  bool _wantsSecondLook(int ply) {
    final r = reviews[ply];
    return r != null && needsSecondLook(review: r, game: game, evals: evals);
  }

  /// Asks for the best of the other moves before [ply] and judges the move
  /// again. (A search without the best move takes about half the time of one
  /// for two lines.)
  Future<void> _lookAgain(EngineSession session, int ply) async {
    final before = evals[ply - 1]!;
    final others = await session.evaluate(
      game.fenBefore(ply),
      depth: depth,
      without: before.bestMove,
    );
    if (_disposed) return;
    evals[ply - 1] = before.withSecondLine(others);
    reviews[ply] = reviewMove(ply: ply, game: game, evals: evals);
  }

  /// Completes a saved analysis that lacks second looks at [plies], and saves
  /// it again. If the engine cannot, the analysis is good as it is.
  Future<void> _settle(List<int> plies) async {
    try {
      final session = await EngineSession.start(await startEngine());
      if (_disposed) {
        await session.dispose();
        return;
      }
      _session = session;
      await session.newGame();
      for (final ply in plies) {
        await _lookAgain(session, ply);
        if (_disposed) return;
        notifyListeners();
      }
      _toCache(replace: true);
    } on Object {
      // Shown without great and brilliant moves; tried again next time.
    } finally {
      final session = _session;
      _session = null;
      await session?.dispose();
    }
    if (_disposed) return;
    _settled = true;
    notifyListeners();
  }

  /// Keeps the finished analysis for next time (in the background).
  void _toCache({bool replace = false}) {
    final c = cache;
    if (c == null) return;
    c
        .save(game, depth, List.of(evals), replace: replace)
        .then<void>((_) {}, onError: (Object _) {});
  }

  void _set(AnalysisStatus s) {
    _status = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session?.dispose();
    super.dispose();
  }
}

/// The saved analysis of [game], when it is complete and needs no engine any
/// more (its second looks are in it too); null otherwise.
Future<List<PositionEval?>?> settledAnalysis(
  AnalysisCache? cache,
  ParsedGame game,
  int depth,
) async {
  final List<PositionEval?>? evals;
  try {
    evals = await cache?.load(game, depth);
  } on Object {
    return null;
  }
  if (evals == null || evals.length != game.plies.length + 1) return null;
  for (var i = 1; i < evals.length; i++) {
    final r = reviewMove(ply: i, game: game, evals: evals);
    if (r != null && needsSecondLook(review: r, game: game, evals: evals)) {
      return null;
    }
  }
  return evals;
}
