import 'dart:async';

import 'package:dartchess/dartchess.dart';

import 'score.dart';
import 'uci_engine.dart';
import 'uci_parser.dart';

/// One candidate line from the engine.
class EngineLine {
  const EngineLine({
    required this.multipv,
    required this.depth,
    required this.score,
    required this.pv,
  });

  /// 1 = the engine's best line, 2 = second best, ...
  final int multipv;
  final int depth;

  /// Evaluation from White's point of view.
  final Score score;

  /// Moves in UCI notation, starting from the evaluated position.
  final List<String> pv;
}

/// The engine's verdict on one position.
class PositionEval {
  const PositionEval({
    required this.fen,
    required this.lines,
    this.bestMove,
    this.depth = 0,
    this.secondLook = false,
  });

  /// A position where the game is over: nothing to search, so no depth.
  PositionEval.over(this.fen, Score result)
    : lines = [EngineLine(multipv: 1, depth: 0, score: result, pv: const [])],
      bestMove = null,
      depth = 0,
      secondLook = false;

  final String fen;

  /// Best line first. Empty when the position is already game over.
  final List<EngineLine> lines;

  /// Best move in UCI notation, or null if the game is over.
  final String? bestMove;

  /// 0 when the engine did not have to search.
  final int depth;

  /// The engine was also asked for its second-best move. It is then in
  /// [lines], unless the engine gave none.
  final bool secondLook;

  /// This evaluation with the runner-up from [others], a search of the same
  /// position without [bestMove]. The first line stays as it is, so a verdict
  /// made with it does not change.
  PositionEval withSecondLine(PositionEval others) => PositionEval(
    fen: fen,
    bestMove: bestMove,
    depth: depth,
    secondLook: true,
    lines: [
      lines.first,
      for (final l
          in others.lines
              .where((l) => l.pv.isNotEmpty && l.pv.first != bestMove)
              .take(1))
        EngineLine(multipv: 2, depth: l.depth, score: l.score, pv: l.pv),
    ],
  );

  /// Evaluation of the position from White's point of view.
  Score get score => lines.first.score;
}

/// Talks UCI to an engine: handshake, options, and one search at a time.
class EngineSession {
  EngineSession._(this._engine) {
    _sub = _engine.output.listen((line) => _handler?.call(line));
  }

  final UciEngine _engine;
  late final StreamSubscription<String> _sub;
  void Function(String line)? _handler;
  Future<void> _tail = Future.value();
  bool _broken = false;
  bool _disposed = false;
  int _multiPv = 1;

  /// Performs the UCI handshake and applies the options.
  static Future<EngineSession> start(
    UciEngine engine, {
    int hashMb = 64,
    int threads = 1,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final session = EngineSession._(engine);
    try {
      await session._request('uci', 'uciok', timeout);
      engine.send('setoption name Hash value $hashMb');
      engine.send('setoption name Threads value $threads');
      await session._request('isready', 'readyok', timeout);
    } catch (_) {
      await session.dispose();
      rethrow;
    }
    return session;
  }

  /// Sets how many candidate lines [evaluate] returns.
  Future<void> setMultiPv(int count) => _enqueue(() => _setMultiPv(count));

  Future<void> _setMultiPv(int count) async {
    if (count == _multiPv) return;
    _engine.send('setoption name MultiPV value $count');
    await _request('isready', 'readyok', const Duration(seconds: 10));
    _multiPv = count;
  }

  /// Tells the engine a new game starts, so it forgets the previous one.
  Future<void> newGame() => _enqueue(() async {
    _engine.send('ucinewgame');
    await _request('isready', 'readyok', const Duration(seconds: 10));
  });

  /// Searches [fen] to [depth] and returns the result from White's side.
  /// Finished games (mate, stalemate, dead position) are scored without
  /// asking the engine. With [without] (a move as the engine prints it), only
  /// the other moves are considered: the best of them is the second-best move.
  /// [lines] asks for that many candidate lines, for this search only.
  Future<PositionEval> evaluate(
    String fen, {
    int depth = 14,
    String? without,
    int? lines,
    Duration timeout = const Duration(seconds: 60),
  }) => _enqueue(() async {
    if (lines == null) return _evaluate(fen, depth, timeout, without);
    // One step in the queue, so no other search ever runs with these lines.
    final before = _multiPv;
    await _setMultiPv(lines);
    try {
      return await _evaluate(fen, depth, timeout, without);
    } finally {
      if (!_broken) await _setMultiPv(before);
    }
  });

  Future<PositionEval> _evaluate(
    String fen,
    int depth,
    Duration timeout, [
    String? without,
  ]) async {
    final Position pos;
    try {
      pos = Chess.fromSetup(Setup.parseFen(fen));
    } on Object catch (e) {
      throw FormatException('Invalid position "$fen": $e');
    }

    if (pos.isCheckmate) {
      return PositionEval.over(fen, Score.checkmate(pos.turn.opposite));
    }
    if (pos.isStalemate || pos.isInsufficientMaterial) {
      return PositionEval.over(fen, const Score.cp(0));
    }

    final latest = <int, UciInfo>{};
    final done = Completer<String>();
    _handler = (line) {
      final info = parseInfoLine(line);
      if (info != null) {
        final prev = latest[info.multipv];
        if (prev == null || info.depth >= prev.depth) {
          latest[info.multipv] = info;
        }
        return;
      }
      final best = parseBestMove(line);
      if (best != null && !done.isCompleted) done.complete(best);
    };
    _engine.send('position fen $fen');
    final only = without == null
        ? ''
        : ' searchmoves ${_movesExcept(pos, without).join(' ')}';
    _engine.send('go depth $depth$only');

    final String bestMove;
    try {
      bestMove = await done.future.timeout(timeout);
    } on TimeoutException {
      // The engine may still print a late `bestmove`, which would corrupt the
      // next search. Refuse further work instead of returning wrong results.
      _broken = true;
      _engine.send('stop');
      throw const EngineException('The engine stopped responding');
    } finally {
      _handler = null;
    }

    final keys = latest.keys.toList()..sort();
    final lines = [
      for (final k in keys)
        EngineLine(
          multipv: k,
          depth: latest[k]!.depth,
          score: _toWhite(latest[k]!, pos.turn),
          pv: latest[k]!.pv,
        ),
    ];
    if (lines.isEmpty) {
      throw const EngineException('The engine returned no evaluation');
    }
    return PositionEval(
      fen: fen,
      lines: lines,
      bestMove: bestMove.isEmpty ? null : bestMove,
      depth: lines.first.depth,
    );
  }

  /// The legal moves as the engine writes them, but for [without].
  static List<String> _movesExcept(Position pos, String without) {
    final moves = <String>[];
    for (final entry in pos.legalMoves.entries) {
      final from = entry.key;
      final role = pos.board.roleAt(from);
      for (final to in entry.value.squares) {
        if (role == Role.king && pos.board.bySide(pos.turn).has(to)) {
          // Castling: the king's own two steps, not "takes the rook".
          moves.add('${from.name}${to > from ? 'g' : 'c'}${from.rank.name}');
        } else if (role == Role.pawn &&
            (to.rank == Rank.first || to.rank == Rank.eighth)) {
          moves.addAll([
            for (final p in 'qrbn'.split('')) from.name + to.name + p,
          ]);
        } else {
          moves.add(from.name + to.name);
        }
      }
    }
    return {...moves}.where((m) => m != without).toList();
  }

  /// UCI scores are relative to the side to move; we always store White's.
  static Score _toWhite(UciInfo info, Side turn) {
    if (info.mate == 0) return Score.checkmate(turn.opposite);
    final score = info.mate != null
        ? Score.mate(info.mate!)
        : Score.cp(info.cp!);
    return turn == Side.white ? score : score.negated;
  }

  Future<void> _request(String command, String expect, Duration timeout) {
    final done = Completer<void>();
    _handler = (line) {
      if (line.trim() == expect && !done.isCompleted) done.complete();
    };
    _engine.send(command);
    return done.future
        .timeout(
          timeout,
          onTimeout: () {
            _broken = true;
            throw EngineException('The engine did not answer "$command"');
          },
        )
        .whenComplete(() => _handler = null);
  }

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final result = _tail.then((_) {
      if (_disposed) throw const EngineException('Engine was shut down');
      if (_broken) throw const EngineException('The engine is not responding');
      return task();
    });
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _sub.cancel();
    await _engine.dispose();
  }
}
