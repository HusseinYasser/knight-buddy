import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../engine/engine_session.dart';
import '../engine/score.dart';
import '../engine/uci_engine.dart';
import '../models/parsed_game.dart';
import 'move_review.dart';
import 'opening_book.dart';

/// One move of the side line, and who made it.
class ExploreMove {
  const ExploreMove(this.ply, {required this.byEngine});

  final PlyInfo ply;

  /// The engine's own reply (Engine replies on), not a move the user chose.
  final bool byEngine;
}

/// "What if?" from a moment of a game: the user leaves the game at
/// [baseIndex] and tries moves; the engine looks at every position live and,
/// with [engineReplies] on, answers each move for the other side.
///
/// One side line at a time: a move from an earlier point of the line cuts the
/// rest of it. Nothing here is saved anywhere (no profile, no cache, no
/// stats): it lives as long as the explore session.
class ExploreController extends ChangeNotifier {
  ExploreController({
    required this.game,
    required this.baseIndex,
    required this.gameEvals,
    required this.startEngine,
    bool engineReplies = true,
    this.replyPause = const Duration(milliseconds: 350),
    this.quickDepth = 8,
    this.depth = 14,
    this.deepDepth = 18,
    this.book,
  }) {
    _engineReplies = engineReplies;
  }

  /// The game being explored and the position the line starts from (0 = the
  /// start position, n = after ply n).
  final ParsedGame game;
  final int baseIndex;

  /// The game's own analysis (entries may be null while it is running).
  final List<PositionEval?> gameEvals;
  final Future<UciEngine> Function() startEngine;

  /// Null: the bundled opening book.
  final OpeningBook? book;

  /// Wait before the engine's reply appears, so the user sees their own move
  /// land first. Zero when motion is reduced.
  Duration replyPause;

  /// Search depths: a quick first look, the depth moves are judged at (and the
  /// engine replies from), then a deeper look at the position on the board.
  final int quickDepth;
  final int depth;
  final int deepDepth;

  final _line = <ExploreMove>[];
  int _cursor = 0;
  final _evals = <String, PositionEval>{};
  late bool _engineReplies;
  bool _disposed = false;

  EngineSession? _session;
  Future<EngineSession?>? _starting;
  bool _working = false;
  String? _engineError;

  /// The position the engine should reply to (after a move of the user's).
  String? _replyTo;
  Timer? _replyTimer;

  // --- What the screen reads ---

  List<ExploreMove> get line => List.unmodifiable(_line);

  /// 0 = the position the line starts from, n = after the line's move n.
  int get cursor => _cursor;

  bool get engineReplies => _engineReplies;

  /// True while the engine is looking at the position on the board.
  bool get thinking => _working;

  /// True while the engine's reply to the user's last move is on its way:
  /// the board waits for it.
  bool get replyPending => _replyTo != null && _replyTo == fen;

  /// Set when the engine could not be started or stopped answering.
  String? get engineError => _engineError;

  /// The game's own number of the first line move (for "From move N").
  int get firstPly => baseIndex + 1;

  String get baseFen =>
      baseIndex == 0 ? game.startFen : game.plies[baseIndex - 1].fenAfter;

  String get fen => _cursor == 0 ? baseFen : _line[_cursor - 1].ply.fenAfter;

  Position get position => Chess.fromSetup(Setup.parseFen(fen));

  Move? get lastMove => _cursor == 0
      ? (baseIndex == 0 ? null : game.plies[baseIndex - 1].move)
      : _line[_cursor - 1].ply.move;

  /// The engine's verdict on the position on the board, at the best depth so
  /// far (null before the first result).
  PositionEval? get eval => _evalOf(_cursor);

  /// The game followed by the line up to its end, numbered like the game.
  ParsedGame get lineGame =>
      game.branch(baseIndex, [for (final m in _line) m.ply]);

  /// Evaluations for [lineGame]: the game's own up to [baseIndex] (or a live
  /// one when the game's is missing), then the line's.
  List<PositionEval?> get lineEvals => [
    for (var i = 0; i <= baseIndex + _line.length; i++)
      i <= baseIndex
          ? (_evals[_fenAtGame(i)] ?? gameEvals[i])
          : _evals[_line[i - baseIndex - 1].ply.fenAfter],
  ];

  /// The ply number of the line move at the cursor in [lineGame].
  int get ply => baseIndex + _cursor;

  /// The verdict on the line move at the cursor, once both positions around it
  /// are analysed (null at the start of the line).
  MoveReview? get review {
    if (_cursor == 0 || _line[_cursor - 1].byEngine) return null;
    // No great or brilliant moves here: they need a second search, and the
    // engine is busy keeping up with the board.
    return reviewMove(
      ply: ply,
      game: lineGame,
      evals: lineEvals,
      book: book,
      specials: false,
    );
  }

  /// Verdicts for [lineGame], indexed by ply like the game's (only the line's
  /// own moves are filled in).
  List<MoveReview?> get lineReviews {
    final g = lineGame;
    final e = lineEvals;
    return [
      for (var i = 0; i < e.length; i++)
        // The engine's own replies get no verdict: it is always its own
        // top choice, and praising that says nothing.
        i <= baseIndex || _line[i - baseIndex - 1].byEngine
            ? null
            : reviewMove(
                ply: i,
                game: g,
                evals: e,
                book: book,
                specials: false,
              ),
    ];
  }

  /// "Checkmate: White wins." and the like, when the line ended the game.
  String? get gameOver {
    final pos = position;
    if (pos.isCheckmate) {
      final winner = pos.turn.opposite == Side.white ? 'White' : 'Black';
      return 'Checkmate. $winner wins.';
    }
    if (pos.isStalemate) return 'Stalemate. It is a draw.';
    if (pos.isInsufficientMaterial) {
      return 'Draw: neither side can checkmate.';
    }
    if (pos.halfmoves >= 100) return 'Draw by the fifty-move rule.';
    return null;
  }

  /// The engine's best move for the position on the board, if it is legal.
  Move? get bestMove => _legalBest(eval, position);

  // --- What the user does ---

  set engineReplies(bool on) {
    if (on == _engineReplies) return;
    _engineReplies = on;
    if (!on) _cancelReply();
    notifyListeners();
  }

  /// Plays [move] (the user's) from the position on the board. Moves after
  /// the cursor are cut. Returns false for an illegal move.
  bool play(Move move) => _play(move, byEngine: false);

  /// Plays the engine's best move for the side to move, as the user's move
  /// (so the engine replies to it when Engine replies is on). False when the
  /// engine has no move yet.
  bool playBest() {
    final best = bestMove;
    if (best == null) return false;
    return _play(best, byEngine: false);
  }

  /// One step back; with Engine replies on, the engine's reply and the move
  /// before it go back together.
  void back() {
    if (_cursor == 0) return;
    _cancelReply();
    final pairs = _engineReplies && _line[_cursor - 1].byEngine && _cursor >= 2;
    _cursor -= pairs ? 2 : 1;
    _onPosition();
  }

  /// One step forward along the line (two when the next move is followed by
  /// the engine's reply and replies are on).
  void forward() {
    if (_cursor >= _line.length) return;
    _cancelReply();
    final pairs =
        _engineReplies &&
        _cursor + 1 < _line.length &&
        _line[_cursor + 1].byEngine;
    _cursor += pairs ? 2 : 1;
    _onPosition();
  }

  /// Jumps to the line's move [n] (0 = the start of the line).
  void goTo(int n) {
    _cancelReply();
    _cursor = n.clamp(0, _line.length).toInt();
    _onPosition();
  }

  /// Starts looking at the first position (call once, after creating).
  void start() => _onPosition();

  // --- Inside ---

  bool _play(Move move, {required bool byEngine}) {
    final pos = position;
    var m = move;
    if (m is NormalMove) m = pos.normalizeMove(m);
    if (!pos.isLegal(m)) return false;
    final (after, san) = pos.makeSan(m);
    _cancelReply();
    _line.removeRange(_cursor, _line.length);
    _line.add(
      ExploreMove(
        PlyInfo(san: san, move: m, fenAfter: after.fen, ply: 0),
        byEngine: byEngine,
      ),
    );
    _cursor = _line.length;
    final over = _isOver(after);
    if (over) {
      _evals[after.fen] = PositionEval.over(
        after.fen,
        after.isCheckmate
            ? Score.checkmate(after.turn.opposite)
            : const Score.cp(0),
      );
    }
    if (!byEngine && _engineReplies && _engineError == null && !over) {
      _replyTo = after.fen;
    }
    _onPosition();
    return true;
  }

  void _onPosition() {
    notifyListeners();
    _maybeReply();
    _pump();
  }

  String _fenAtGame(int i) =>
      i == 0 ? game.startFen : game.plies[i - 1].fenAfter;

  /// The FEN of the line position [n] (0 = the start of the line).
  String _fenAt(int n) => n == 0 ? baseFen : _line[n - 1].ply.fenAfter;

  PositionEval? _evalOf(int n) {
    final f = _fenAt(n);
    return _evals[f] ?? (n == 0 ? gameEvals[baseIndex] : null);
  }

  int _depthOf(String f) => _evals[f]?.depth ?? -1;

  /// What the engine should look at next: the board first, then the position
  /// before it (so the move can be judged), then the board again, deeper.
  ({String fen, int depth})? _nextJob() {
    final here = fen;
    final over = gameOverFor(here);
    if (!over) {
      if (_depthOf(here) < quickDepth) return (fen: here, depth: quickDepth);
      if (_depthOf(here) < depth) return (fen: here, depth: depth);
    }
    if (_cursor > 0) {
      final before = _fenAt(_cursor - 1);
      final known = _evalOf(_cursor - 1);
      if (!gameOverFor(before) && (known == null || known.depth < depth)) {
        return (fen: before, depth: depth);
      }
    }
    if (!over && _depthOf(here) < deepDepth) {
      return (fen: here, depth: deepDepth);
    }
    return null;
  }

  static bool _isOver(Position pos) => pos.isGameOver || pos.halfmoves >= 100;

  static bool gameOverFor(String f) {
    try {
      return _isOver(Chess.fromSetup(Setup.parseFen(f)));
    } on Object {
      return true;
    }
  }

  /// Keeps the engine busy with [_nextJob] until there is nothing left to
  /// look at. One search at a time; a result for a position that is no longer
  /// on the board is kept (it is still right) but nothing waits for it.
  Future<void> _pump() async {
    if (_working || _disposed || _engineError != null) return;
    _working = true;
    if (!_disposed) notifyListeners();
    try {
      while (!_disposed) {
        final job = _nextJob();
        if (job == null) break;
        final session = await _engine();
        if (session == null || _disposed) break;
        final result = await session.evaluate(job.fen, depth: job.depth);
        if (_disposed) return;
        // Counted at the depth asked for: an engine may stop early (a forced
        // move, a shallow test engine), and the answer is final either way.
        if (job.depth > _depthOf(job.fen)) {
          _evals[job.fen] = PositionEval(
            fen: result.fen,
            lines: result.lines,
            bestMove: result.bestMove,
            depth: job.depth,
          );
        }
        notifyListeners();
        _maybeReply();
      }
    } on EngineException catch (e) {
      if (_disposed) return;
      _engineError = e.message;
    } on Object {
      if (_disposed) return;
      _engineError = 'The engine stopped working';
    } finally {
      _working = false;
      // No reply will come: the board must not stay locked waiting for it.
      if (_engineError != null) _cancelReply();
      if (!_disposed) notifyListeners();
    }
  }

  Future<EngineSession?> _engine() {
    final s = _session;
    if (s != null) return Future.value(s);
    return _starting ??= () async {
      try {
        final session = await EngineSession.start(await startEngine());
        if (_disposed) {
          await session.dispose();
          return null;
        }
        _session = session;
        return session;
      } on Object {
        _engineError = 'Engine not available';
        return null;
      }
    }();
  }

  /// With Engine replies on, answers the user's last move once the engine
  /// has looked at the position deeply enough.
  void _maybeReply() {
    final target = _replyTo;
    if (target == null || _replyTimer != null) return;
    if (target != fen || !_engineReplies) {
      _replyTo = null;
      return;
    }
    final e = _evals[target];
    if (e == null || e.depth < depth) return;
    final move = _legalBest(e, position);
    if (move == null) {
      _replyTo = null;
      return;
    }
    _replyTimer = Timer(replyPause, () {
      _replyTimer = null;
      if (_disposed || _replyTo != target || fen != target) return;
      _replyTo = null;
      _play(move, byEngine: true);
    });
  }

  void _cancelReply() {
    _replyTimer?.cancel();
    _replyTimer = null;
    _replyTo = null;
  }

  static Move? _legalBest(PositionEval? e, Position pos) {
    final uci = e?.bestMove;
    if (uci == null) return null;
    var move = Move.parse(uci);
    if (move == null) return null;
    if (move is NormalMove) move = pos.normalizeMove(move);
    return pos.isLegal(move) ? move : null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelReply();
    _session?.dispose();
    _starting?.then((s) => s?.dispose(), onError: (_) {});
    super.dispose();
  }
}
