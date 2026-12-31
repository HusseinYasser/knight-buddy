import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../analysis/move_review.dart';
import '../analysis/opening_book.dart';
import '../coach/move_caption.dart';
import '../coach/san_line.dart' show parseUciMove;
import '../engine/engine_session.dart';
import '../engine/uci_engine.dart';
import '../learning/mistake_tag.dart';
import '../models/parsed_game.dart';
import 'coach_chat.dart';
import 'coach_level.dart';
import 'coach_move_picker.dart';

enum CoachGameStatus { yourMove, coachThinking, over, engineFailed }

/// One game against the coach: the moves, what the coach says about them, and
/// the engine behind both.
///
/// The engine does two jobs in turn: a quick look at every legal move, from
/// which the coach picks one of its level ([CoachMovePicker]), and a proper
/// look at each position, by which the user's moves are judged and everything
/// the coach claims is checked.
class CoachGameController extends ChangeNotifier {
  CoachGameController({
    required this.user,
    required this.level,
    required this.startEngine,
    this.pause = const Duration(milliseconds: 700),
    this.depth = 14,
    this.book,
    math.Random? random,
  }) : _picker = CoachMovePicker(
         style: CoachStyle.forLevel(level.value),
         random: random,
         book: book,
       );

  /// The PGN event name of these games, by which the viewer knows them.
  static const coachEvent = 'Game against the coach';

  /// The user's name in [toGame].
  static const userName = 'You';

  final Side user;
  final CoachLevel level;
  final Future<UciEngine> Function() startEngine;

  /// The least time the coach takes for a move.
  final Duration pause;
  final int depth;
  final OpeningBook? book;
  final CoachMovePicker _picker;

  final _plies = <PlyInfo>[];

  /// What the coach said about the user's moves, by the number of the move.
  final _remarks = <int, CoachRemark>{0: const CoachRemark(CoachChat.greeting)};

  /// A move was just taken back: nothing is said until the next one.
  bool _hushed = false;
  final _evals = <String, PositionEval>{};

  /// Searches still running, so no position is searched twice.
  final _looking = <String, Future<PositionEval>>{};

  CoachGameStatus _status = CoachGameStatus.yourMove;
  CoachResult? _result;
  String _ending = '';
  bool _helped = false;
  bool _disposed = false;

  /// Bumped whenever the position changes, so work for an older one stops.
  int _turn = 0;
  EngineSession? _session;
  Future<EngineSession>? _starting;

  // --- What the screen reads ---

  List<PlyInfo> get plies => List.unmodifiable(_plies);

  /// What the coach has to say about the position on the board, or null. A
  /// remark about a move goes when the user moves again or takes it back.
  CoachRemark? get remark => _hushed ? null : remarkAt(_plies.length);

  /// What the coach said when [n] moves had been played: about the user's
  /// move that led there, or the one the coach had just answered.
  CoachRemark? remarkAt(int n) {
    final own = n > 0 && n.isOdd == (user == Side.white) ? n : n - 1;
    return _remarks[math.max(0, own)];
  }

  CoachGameStatus get status => _status;
  bool get isOver => _status == CoachGameStatus.over;

  /// Null until the game is over.
  CoachResult? get result => _result;

  /// How it ended, such as "Checkmate. You win!".
  String get ending => _ending;

  /// The user took a move back.
  bool get helped => _helped;

  /// Too short to say anything about the user's strength.
  bool get counts => _userMoves >= 5 || (isOver && position.isCheckmate);

  int get _userMoves =>
      user == Side.white ? (_plies.length + 1) ~/ 2 : _plies.length ~/ 2;

  String get fen => _plies.isEmpty ? kInitialFEN : _plies.last.fenAfter;
  Position get position => _at(fen);

  /// The position after the first [n] moves, to look back at.
  Position positionAt(int n) => _at(_fenAt(n));
  Move? get lastMove => _plies.lastOrNull?.move;

  bool get canTakeBack =>
      _userMoves > 0 &&
      (_status == CoachGameStatus.yourMove ||
          _status == CoachGameStatus.coachThinking);

  /// The game so far, for the review afterwards.
  ParsedGame toGame({DateTime? now}) {
    final d = now ?? DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final coach = 'Coach (${level.value})';
    return ParsedGame.fromPlies(
      _plies,
      headers: {
        'Event': coachEvent,
        'Date': '${d.year}.${two(d.month)}.${two(d.day)}',
        'White': user == Side.white ? userName : coach,
        'Black': user == Side.black ? userName : coach,
        'Result': switch (_result) {
          null => '*',
          CoachResult.draw => '1/2-1/2',
          CoachResult.win => user == Side.white ? '1-0' : '0-1',
          CoachResult.loss => user == Side.white ? '0-1' : '1-0',
        },
      },
    );
  }

  // --- What the user does ---

  /// Call once: the coach moves first when the user has Black.
  void start() => _go();

  /// Plays the user's [move]. False when it is not their turn or not legal.
  bool play(Move move) {
    if (_status != CoachGameStatus.yourMove || position.turn != user) {
      return false;
    }
    if (!_push(move)) return false;
    _hushed = false;
    _go();
    return true;
  }

  /// Goes back to before the user's last move.
  void takeBack() {
    if (!canTakeBack) return;
    _helped = true;
    _hushed = true;
    do {
      _plies.removeLast();
    } while (position.turn != user);
    _remarks.removeWhere((ply, _) => ply > _plies.length);
    _go();
  }

  void resign() {
    if (isOver) return;
    _finish(CoachResult.loss, 'You resigned.');
  }

  /// Tries again after the engine failed.
  Future<void> retry() async {
    if (_status != CoachGameStatus.engineFailed) return;
    await _stopEngine();
    if (!_disposed) _go();
  }

  // --- The game ---

  bool _push(Move move) {
    final pos = position;
    var m = move;
    if (m is NormalMove) m = pos.normalizeMove(m);
    if (!pos.isLegal(m)) return false;
    final (after, san) = pos.makeSan(m);
    _plies.add(
      PlyInfo(san: san, move: m, fenAfter: after.fen, ply: _plies.length + 1),
    );
    return true;
  }

  void _go() => unawaited(_run(++_turn));

  bool _stale(int turn) => _disposed || turn != _turn;

  /// Everything that follows from the position now on the board: the verdict
  /// on the user's move, the coach's move, and what to say before the user's
  /// next one. Stops as soon as the board has moved on.
  Future<void> _run(int turn) async {
    try {
      if (position.turn != user) {
        _status = CoachGameStatus.coachThinking;
        notifyListeners();
        if (_endIfOver()) return;
        await _judgeLastMove(turn);
        if (_stale(turn)) return;
        await _coachMove(turn);
        if (_stale(turn)) return;
      }
      if (_endIfOver()) return;
      _status = CoachGameStatus.yourMove;
      notifyListeners();
      // Looked at while the user thinks, so their move is judged sooner.
      await _look(fen);
    } on Object {
      if (_stale(turn)) return;
      _status = CoachGameStatus.engineFailed;
      notifyListeners();
    }
  }

  Future<void> _coachMove(int turn) async {
    final pos = position;
    final waited = pause == Duration.zero
        ? Future<void>.value()
        : Future<void>.delayed(pause);
    final session = await _engine();
    final wide = await session.evaluate(
      pos.fen,
      depth: _picker.style.depth,
      lines: _picker.style.lines,
    );
    if (_stale(turn)) return;
    final last = lastMove;
    final move = _picker.pick(
      pos: pos,
      eval: wide,
      ply: _plies.length + 1,
      lastTo: last is NormalMove ? last.to : null,
    );
    await waited;
    if (_stale(turn)) return;
    if (move == null || !_push(move)) {
      throw const EngineException('The coach found no move');
    }
  }

  /// Says why the user's last move was good or bad.
  Future<void> _judgeLastMove(int turn) async {
    final ply = _plies.length;
    if (ply == 0) return;
    await _look(_fenAt(ply - 1));
    if (_stale(turn)) return;
    final after = await _look(fen);
    if (_stale(turn)) return;

    final game = ParsedGame.fromPlies(_plies);
    final evals = List<PositionEval?>.generate(
      ply + 1,
      (i) => _evals[_fenAt(i)],
    );
    final review = reviewMove(
      ply: ply,
      game: game,
      evals: evals,
      book: book,
      specials: false,
    );
    final context = MoveContext.fromAnalysis(
      game: game,
      evals: evals,
      ply: ply,
      review: review,
    );
    if (review == null || context == null) return;
    final serious = review.isMistakeOrWorse || review.isMiss;
    final tags = serious ? tagMistake(context) : const <MistakeTag>[];
    final before = positionAt(ply - 1);
    final best = switch (context.bestUci) {
      null => null,
      final uci => parseUciMove(before, uci),
    };
    final said = CoachChat.about(
      review,
      caption: MoveCaptioner(you: user)
          .forPly(game: game, evals: evals, ply: ply, review: review),
      slip: tags.isEmpty
          ? null
          : CoachChat.slip(tags.first, after: position, reply: after.bestMove),
      bestSan: best == null ? null : before.makeSan(best).$2,
      bestDoes: best == null
          ? null
          : CoachChat.does(before.fen, context.bestUci!, you: user),
      threat: _threat(after.bestMove),
    );
    if (said == null) return;
    _remarks[ply] = said;
    notifyListeners();
  }

  /// What the coach can do now with the engine's [reply], when that does
  /// something worth saying.
  String? _threat(String? reply) {
    if (reply == null) return null;
    final pos = position;
    final move = parseUciMove(pos, reply);
    if (move == null) return null;
    final does = CoachChat.does(pos.fen, reply, you: user);
    if (does == null) return null;
    return 'Now I can play ${pos.makeSan(move).$2}: it $does.';
  }

  bool _endIfOver() {
    final pos = position;
    if (pos.isCheckmate) {
      final won = pos.turn != user;
      _finish(
        won ? CoachResult.win : CoachResult.loss,
        won ? 'Checkmate. You win!' : 'Checkmate. I win this one.',
      );
    } else if (pos.isStalemate) {
      _finish(CoachResult.draw, 'Stalemate. It is a draw.');
    } else if (pos.isInsufficientMaterial) {
      _finish(CoachResult.draw, 'Draw: neither side can checkmate.');
    } else if (pos.halfmoves >= 100) {
      _finish(CoachResult.draw, 'Draw by the fifty-move rule.');
    } else if (_repeated) {
      _finish(CoachResult.draw, 'Draw: the same position came three times.');
    } else {
      return false;
    }
    return true;
  }

  bool get _repeated {
    String key(String fen) => fen.split(' ').take(4).join(' ');
    final now = key(fen);
    var n = 0;
    for (var i = 0; i <= _plies.length; i++) {
      if (key(_fenAt(i)) == now) n++;
    }
    return n >= 3;
  }

  void _finish(CoachResult result, String ending) {
    _turn++;
    _result = result;
    _ending = ending;
    _status = CoachGameStatus.over;
    // The review wants the engine next, and only one can run.
    unawaited(_stopEngine());
    notifyListeners();
  }

  // --- The engine ---

  String _fenAt(int n) => n == 0 ? kInitialFEN : _plies[n - 1].fenAfter;

  static Position _at(String fen) => Chess.fromSetup(Setup.parseFen(fen));

  Future<PositionEval> _look(String fen) async {
    final known = _evals[fen];
    if (known != null) return known;
    final running = _looking[fen];
    if (running != null) return running;
    final search = _looking[fen] = () async {
      final session = await _engine();
      return session.evaluate(fen, depth: depth);
    }();
    try {
      return _evals[fen] = await search;
    } finally {
      if (identical(_looking[fen], search)) _looking.remove(fen);
    }
  }

  Future<EngineSession> _engine() {
    final running = _session;
    if (running != null) return Future.value(running);
    return _starting ??= () async {
      final session = await EngineSession.start(await startEngine());
      if (_disposed || isOver) {
        await session.dispose();
        throw const EngineException('Not needed any more');
      }
      return _session = session;
    }();
  }

  Future<void> _stopEngine() async {
    final starting = _starting;
    _session = null;
    _starting = null;
    _looking.clear();
    try {
      await (await starting)?.dispose();
    } on Object {
      // It never started.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_stopEngine());
    super.dispose();
  }
}
