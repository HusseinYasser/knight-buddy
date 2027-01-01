import 'dart:async';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart' show sanForUci;
import '../coach/mistake_reason.dart';
import '../coach/move_caption.dart';
import '../coach/san_line.dart';
import '../data/app_session.dart';
import '../engine/engine_scope.dart';
import '../models/parsed_game.dart';
import '../puzzles/puzzle.dart';
import '../puzzles/puzzle_judge.dart';
import '../puzzles/puzzle_rounds.dart';
import '../puzzles/puzzle_run.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/board_theme.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/coach_says.dart';
import '../widgets/motion.dart';
import 'game_viewer.dart';
import '../widgets/play_board.dart';
import '../widgets/step_arrows.dart';
import 'open_game.dart';
import 'solver/puzzle_context.dart';
import 'solver/puzzle_words.dart';
import 'solver/round_summary.dart';
import 'solver/session_summary.dart';
import 'solver/solver_buttons.dart';
import 'solver/solver_header.dart';

enum _Phase { playing, checking, replying, solved, gaveUp }

/// Solves a list of puzzles one after another: the user moves the pieces, the
/// coach reacts, the schedule is updated, and a summary closes the session.
class PuzzleSolverScreen extends StatefulWidget {
  const PuzzleSolverScreen({
    super.key,
    required this.puzzles,
    this.judge,
    this.title = 'Your mistakes',
    this.doneLabel = 'Back to puzzles',
    this.pickNext,
    this.onResult,
    this.rounds,
    this.more,
  }) : assert(puzzles.length > 0);

  final List<Puzzle> puzzles;

  /// For sessions whose difficulty follows the player: asked for the puzzle
  /// that comes next (given the ids already in this session), so it can
  /// reflect how the last one went. Null keeps the list as it was.
  final Puzzle? Function(Set<String> used)? pickNext;

  /// Told how each puzzle ended: true when it was solved cleanly (no wrong
  /// move, no hint, no solution shown).
  final void Function(bool clean)? onResult;

  /// For a library theme: what happens after the first round. With it the
  /// session goes on round after round (a summary and "Next 10" in between)
  /// until the theme is used up. Without it, one list and a closing summary.
  final PuzzleRounds? rounds;

  /// Decides whether a move other than the solution is as good. By default the
  /// engine does (or nobody, when there is no engine).
  final PuzzleJudge? judge;
  final String title;

  /// The button that closes the session: names the screen it goes back to.
  final String doneLabel;

  /// The puzzles for another session after this one; empty when none is left.
  /// Null when there is no going on.
  final List<Puzzle> Function()? more;

  @override
  State<PuzzleSolverScreen> createState() => _PuzzleSolverScreenState();
}

class _PuzzleSolverScreenState extends State<PuzzleSolverScreen> {
  static const _headerHeight = 52.0;
  static const _promptHeight = 30.0;
  static const _contextHeight = 24.0;
  static const _buttonsHeight = 52.0;
  static const _stepsHeight = 44.0;

  /// The coach's box: a title and three lines.
  static const _saysHeight = 81.0;

  PuzzleJudge? _judge;
  late final ChessboardController _controller;
  late PuzzleRun _run;
  int _index = 0;
  _Phase _phase = _Phase.playing;
  bool _recorded = false;
  bool _finished = false;
  int _solved = 0;
  int _clean = 0;
  int _wrongInARow = 0;

  CoachMood _mood = CoachMood.normal;
  String? _title;
  String _message = '';
  bool _lineOfMoves = false;
  Set<Shape> _shapes = const {};
  bool _started = false;

  /// The step of the puzzle's line being looked back at (0 = the start), or
  /// null for the position as it stands.
  int? _back;

  /// The solution is still being played out on the board.
  bool _showing = false;

  late List<Puzzle> _puzzles = [...widget.puzzles];

  /// Every puzzle id this session has shown (or lined up), over all rounds, so
  /// nothing comes twice.
  late final Set<String> _seen = {for (final p in widget.puzzles) p.id};

  /// Puzzles already shown in "Practise again" rounds (those start from what
  /// was done before, so the session's [_seen] must not exclude them).
  final Set<String> _practised = {};

  /// The next round, worked out when a round ends (empty: nothing is left).
  List<Puzzle> _nextBatch = const [];
  int _round = 1;

  Puzzle get _puzzle => _puzzles[_index];

  @override
  void initState() {
    super.initState();
    _run = PuzzleRun(_puzzle);
    _controller = ChessboardController(
      game: boardData(_run.position, player: _puzzle.side),
    );
    _message = puzzleTask(_puzzle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    CoachAvatar.precache(context);
    if (!_started) {
      _started = true;
      final start = EngineScope.maybeOf(context);
      _judge =
          widget.judge ??
          (start == null
              ? const StrictJudge()
              : EnginePuzzleJudge(startEngine: start));
    }
  }

  @override
  void dispose() {
    _judge?.dispose();
    _controller.dispose();
    super.dispose();
  }

  // --- The board ---

  void _show(
    Position pos, {
    Move? last,
    required bool interactive,
    bool animate = true,
  }) {
    _controller.updatePosition(
      boardData(pos, last: last, player: interactive ? _puzzle.side : null),
      animate: animate && !motionReduced(context),
      resetPremove: true,
    );
  }

  /// Shows the position after move [n] of the line so far. Only a look: the
  /// pieces can be moved again at the latest position.
  void _look(int n) {
    final line = _run.line;
    final to = n.clamp(0, line.length);
    final live = to == line.length;
    HapticFeedback.selectionClick();
    setState(() => _back = live ? null : to);
    _show(
      Chess.fromSetup(
        Setup.parseFen(to == 0 ? _puzzle.fen : line[to - 1].fenAfter),
      ),
      last: to == 0 ? null : line[to - 1].move,
      interactive: live && _phase == _Phase.playing,
    );
  }

  /// The arrows wait while moves are being played for the user.
  bool get _canLook =>
      _phase != _Phase.checking && _phase != _Phase.replying && !_showing;

  /// The puzzle's moves so far as a game, numbered like the real one.
  ParsedGame get _lineGame {
    final you = _puzzle.side;
    final them = _puzzle.opponent ?? 'Opponent';
    return ParsedGame.fromPlies(
      _run.line,
      startFen: _puzzle.fen,
      headers: {
        'Event': 'Puzzle',
        'White': you == Side.white ? 'You' : them,
        'Black': you == Side.black ? 'You' : them,
      },
    );
  }

  Future<void> _pause(int ms) => motionReduced(context)
      ? Future<void>.value()
      : Future<void>.delayed(Duration(milliseconds: ms));

  // --- What the user does ---

  Future<void> _onMove(Move move, {bool? viaDragAndDrop}) async {
    if (_phase != _Phase.playing || !_run.userToMove) return;
    final run = _run;
    final before = run.position;
    final outcome = run.play(move);

    switch (outcome) {
      case PuzzleOutcome.correct:
        HapticFeedback.lightImpact();
        _wrongInARow = 0;
        setState(() {
          _phase = _Phase.replying;
          _lineOfMoves = false;
          _shapes = const {};
          _mood = CoachMood.normal;
          _title = null;
          _message = 'Good. Keep going.';
        });
        _show(run.position, last: move, interactive: false);
        await _pause(550);
        if (!mounted || !identical(run, _run)) return;
        final reply = run.playReply();
        _show(run.position, last: reply, interactive: true);
        setState(() {
          _phase = _Phase.playing;
          _message = 'Your move again.';
        });
      case PuzzleOutcome.solved:
        _show(run.position, last: move, interactive: false);
        _finishSolved();
      case PuzzleOutcome.unexpected:
        setState(() {
          _phase = _Phase.checking;
          _lineOfMoves = false;
          _mood = CoachMood.thinking;
          _title = null;
          _message = 'Let me check that move...';
        });
        _show(before, interactive: false, animate: false);
        // Library puzzles have one answer by design (a checkmate always
        // counts, see PuzzleRun), so nothing is asked of the engine.
        final PuzzleJudge judge = _puzzle.source == PuzzleSource.library
            ? const StrictJudge()
            : (_judge ?? const StrictJudge());
        final wanted = run.expectedMove;
        final answer = await judge.judge(_puzzle, before, move);
        if (!mounted || !identical(run, _run)) return;
        if (answer == JudgeAnswer.unknown) {
          _notChecked();
        } else if (answer == JudgeAnswer.good &&
            run.acceptAlternative(move) != null) {
          _show(run.position, last: move, interactive: false);
          _finishSolved(
            instead: wanted == null
                ? null
                : anotherGoodMove(
                    fen: before.fen,
                    uci: move.uci,
                    san: before.makeSan(move).$2,
                    pick: before.makeSan(wanted).$2,
                    you: _puzzle.side,
                  ),
          );
        } else {
          _wrong(move, close: answer == JudgeAnswer.close);
        }
    }
  }

  /// The engine failed while it looked at the move: the player keeps a clean
  /// try and moves again.
  void _notChecked() {
    _show(_run.position, interactive: true, animate: false);
    setState(() {
      _phase = _Phase.playing;
      _lineOfMoves = false;
      _mood = CoachMood.thinking;
      _title = 'I could not check that';
      _message = 'It does not count as a mistake. Please try again.';
    });
  }

  /// [close]: a decent move, only not the best one.
  void _wrong(Move move, {bool close = false}) {
    HapticFeedback.heavyImpact();
    _run.wrongMoves++;
    _wrongInARow++;
    _show(_run.position, interactive: true, animate: false);
    setState(() {
      _phase = _Phase.playing;
      _lineOfMoves = false;
      _mood = close ? CoachMood.thinking : CoachMood.worried;
      _title = close ? 'Good try' : 'Not that one';
      _message =
          _sameAsInGame(move) ??
          switch (_wrongInARow) {
            _ when close =>
              'That is a decent move, but there is a better one.'
                  '${_wrongInARow > 1 ? ' A hint can point you the right way.' : ''}',
            1 => 'Look again.',
            2 => 'Still not it. A hint can point you the right way.',
            _ => 'You can also see the solution and try the next one.',
          };
    });
  }

  /// [instead]: what to say when another good move was played than the one the
  /// puzzle asked for.
  void _finishSolved({String? instead}) {
    HapticFeedback.mediumImpact();
    final puzzle = _puzzle;
    final clean = _run.clean;
    _solved++;
    if (clean) _clean++;
    _record(solved: true, clean: clean);

    final best = sanForUci(puzzle.fen, puzzle.solution.first) ?? '';
    final text = instead ?? _why(puzzle, best);
    setState(() {
      _phase = _Phase.solved;
      _lineOfMoves = false;
      _shapes = const {};
      _mood = CoachMood.celebrating;
      _title = clean ? 'Solved!' : 'Solved';
      _message = text;
    });
    if (instead == null) unawaited(_playFollowUp());
  }

  /// Why the move played in the game was a mistake (own puzzles).
  MistakeReason? get _reason => _puzzle.mistake?.reason;

  /// The move from the game, tried again: what is wrong with it.
  String? _sameAsInGame(Move move) {
    if (!_run.isMoveFromGame(move)) return null;
    final reason = _reason;
    if (reason == null || (reason.loses == null && reason.matedIn == null)) {
      return 'That is what you played in the game. Look for something better.';
    }
    return 'You played that in the game. '
        '${reason.problem(you: _puzzle.side)}';
  }

  /// Plays what is left of the engine's line after the solution, when its point
  /// only shows then: taking back, for example. The moves can be stepped
  /// through afterwards.
  Future<void> _playFollowUp() async {
    if (_puzzle.mateIn != null) return;
    final found = _puzzle.solution.length - 1;
    final moves = [...?_reason?.followUp.skip(found)];
    if (moves.isEmpty || _run.position.isGameOver) return;
    final run = _run;
    setState(() => _showing = true);
    for (final uci in moves) {
      await _pause(900);
      if (!mounted || !identical(run, _run)) return;
      final move = parseUciMove(run.position, uci);
      if (move == null) break;
      run.follow(move);
      _show(run.position, last: move, interactive: false);
      setState(() {});
    }
    setState(() => _showing = false);
  }

  String _why(Puzzle puzzle, String san) {
    final mate = puzzle.mateIn;
    if (mate != null) {
      return mate == 1
          ? '$san is checkmate.'
          : '$san starts a forced checkmate in $mate.';
    }
    final reason = _reason;
    if (reason != null && reason.concrete) {
      return [
        reason.problem(you: puzzle.side),
        if (reason.wins case final wins?)
          winningMoves(puzzle.fen, [
            puzzle.solution.first,
            ...reason.followUp,
          ], wins)
        else
          ?reason.better(you: puzzle.side),
      ].join(' ');
    }
    // A library puzzle ends when its point is made.
    final wins = winsBy(
      Chess.fromSetup(Setup.parseFen(puzzle.fen)),
      puzzle.solution,
      puzzle.side,
    );
    if (wins != null) return winningMoves(puzzle.fen, puzzle.solution, wins);
    final said = MoveCaptioner(you: puzzle.side)
        .purposeOnly(
          fenBefore: puzzle.fen,
          uci: puzzle.solution.first,
          mover: puzzle.side,
        )
        ?.text;
    if (said != null) return '$san: $said';
    return reason?.standing(you: puzzle.side) ??
        '$san was the strongest move here.';
  }

  void _record({required bool solved, required bool clean}) {
    if (_recorded) return;
    _recorded = true;
    SessionScope.maybeOf(context)?.puzzles
        .record(_puzzle.id, solved: solved, clean: clean);
    widget.onResult?.call(solved && clean);
  }

  void _hint() {
    if (_phase != _Phase.playing) return;
    final expected = _run.expectedMove;
    if (expected is! NormalMove) return;
    if (_back != null) _look(_run.line.length);
    final level = _run.nextHint();
    HapticFeedback.selectionClick();
    setState(() {
      _lineOfMoves = false;
      _shapes = level == 1
          ? {Circle(color: bestMoveArrowColor, orig: expected.from)}
          : {
              Arrow(
                color: bestMoveArrowColor,
                orig: expected.from,
                dest: destinationOf(_run.position, expected),
              ),
            };
      _mood = CoachMood.thinking;
      _title = 'Hint';
      _message = level == 1
          ? 'Try moving the piece on ${expected.from.name}.'
          : 'Move it as the arrow shows.';
    });
  }

  Future<void> _showSolution() async {
    if (_phase != _Phase.playing) return;
    final run = _run;
    final moves = run.revealSolution();
    final puzzle = _puzzle;
    _record(solved: false, clean: false);
    final sans = uciLineToSan(puzzle.fen, puzzle.solution, maxPlies: 6);
    setState(() {
      _showing = true;
      _back = null;
      _phase = _Phase.gaveUp;
      _lineOfMoves = sans.isNotEmpty;
      _shapes = const {};
      _mood = CoachMood.normal;
      _title = 'The solution';
      _message = sans.isEmpty
          ? 'Watch the board.'
          : formatSanLine(
              sans,
              fullmove: int.tryParse(puzzle.fen.split(' ').last) ?? 1,
              turn: puzzle.side,
            );
    });
    // Looking back may have left an earlier position on the board.
    _show(run.position, last: run.line.lastOrNull?.move, interactive: false);
    for (final move in moves) {
      await _pause(700);
      if (!mounted || !identical(run, _run)) return;
      run.follow(move);
      _show(run.position, last: move, interactive: false);
    }
    setState(() {
      _showing = false;
      if (puzzle.mateIn == null) {
        _lineOfMoves = false;
        _message = _why(
          puzzle,
          sanForUci(puzzle.fen, puzzle.solution.first) ?? '',
        );
      }
    });
    await _playFollowUp();
  }

  void _next() {
    if (_index + 1 >= _puzzles.length) {
      final rounds = widget.rounds;
      if (rounds != null) _nextBatch = rounds.next(_seen, rounds.size);
      if (widget.more case final more?) _nextBatch = more();
      setState(() => _finished = true);
      return;
    }
    final pick = widget.pickNext;
    if (pick != null) {
      // The next puzzle is chosen now, so it follows how this one went.
      // Those still waiting in this round may be chosen too: they were picked
      // for the level as it was, and each is chosen again when its turn comes.
      final played = {for (final p in _puzzles.take(_index + 1)) p.id};
      final waiting = {
        for (final p in _puzzles.skip(_index + 1))
          if (!played.contains(p.id)) p.id,
      };
      final next = pick(_seen.difference(waiting));
      if (next != null) {
        final slot = _puzzles[_index + 1].id;
        if (waiting.contains(slot)) _seen.remove(slot);
        _seen.add(next.id);
        _puzzles[_index + 1] = next;
      }
    }
    _index++;
    _openPuzzle();
  }

  /// Shows the puzzle at [_index] from the start.
  void _openPuzzle() {
    _run = PuzzleRun(_puzzle);
    _back = null;
    _showing = false;
    _recorded = false;
    _wrongInARow = 0;
    _show(_run.position, interactive: true, animate: false);
    setState(() {
      _phase = _Phase.playing;
      _lineOfMoves = false;
      _shapes = const {};
      _mood = CoachMood.normal;
      _title = null;
      _message = puzzleTask(_puzzle);
    });
  }

  /// Starts another round with [batch] (a summary's "Next 10" or "Practise
  /// again").
  void _startRound(List<Puzzle> batch, {bool practice = false}) {
    if (batch.isEmpty) return;
    _puzzles = [...batch];
    _seen.addAll(batch.map((p) => p.id));
    if (practice) _practised.addAll(batch.map((p) => p.id));
    _index = 0;
    _round++;
    _solved = 0;
    _clean = 0;
    _nextBatch = const [];
    _finished = false;
    _openPuzzle();
  }

  Future<void> _openGame() async {
    final puzzle = _puzzle;
    final pgn = puzzle.pgn;
    final ply = puzzle.ply;
    if (pgn == null || ply == null) return;
    final ParsedGame game;
    try {
      game = ParsedGame.fromPgn(pgn);
    } on FormatException {
      return;
    }
    // The game is analysed with the engine this screen may still hold.
    if (_judge case final EnginePuzzleJudge judge) unawaited(judge.release());
    await openGameViewer(
      context,
      fromChessCom: true,
      game: game,
      pgn: pgn,
      orientation: puzzle.side,
      // Show the position after the mistake, so the move is on the board.
      initialIndex: ply,
    );
  }

  /// Opens the puzzle's moves in the game review: the engine's opinion of
  /// every position, and any move can be tried from any of them. Nothing is
  /// saved.
  Future<void> _analyze() async {
    if (_judge case final EnginePuzzleJudge judge) unawaited(judge.release());
    final at = _back ?? _run.line.length;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameViewer(
          game: _lineGame,
          initialOrientation: _puzzle.side,
          initialIndex: at,
          isPuzzle: true,
        ),
      ),
    );
  }

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    if (_finished) return _summary();
    final theme = Theme.of(context);
    final done = _phase == _Phase.solved || _phase == _Phase.gaveUp;
    final media = MediaQuery.of(context);
    final about = _back == null
        ? null
        : aboutPuzzleStep(
            _back!,
            game: _lineGame,
            puzzle: _puzzle,
            playing: _phase == _Phase.playing,
          );

    return BoardScreenText(
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // On its side there is width to spare: the arrows go next to
              // the buttons.
              final wide = constraints.maxWidth > constraints.maxHeight;
              final fixed =
                  _headerHeight +
                  _promptHeight +
                  _contextHeight +
                  _saysHeight +
                  (wide ? 0 : _stepsHeight) +
                  _buttonsHeight +
                  Space.sm * 3 +
                  Space.lg +
                  media.padding.bottom;
              final boardSize = (constraints.maxHeight - fixed)
                  .clamp(120.0, constraints.maxWidth)
                  .toDouble();
              // The coach has the room above the board: what is needed, and
              // more of it until the board sits in the middle of the screen.
              final spare = constraints.maxHeight - fixed - boardSize;
              final middle =
                  (constraints.maxHeight - boardSize) / 2 -
                  _headerHeight -
                  _promptHeight;
              // On a phone on its side there is less than that: the box
              // takes the space between the rows too, and then shrinks.
              final top = spare <= 0
                  ? (_saysHeight + spare + Space.sm * 3).clamp(0.0, _saysHeight)
                  : middle.clamp(_saysHeight, _saysHeight + spare);
              return Column(
                children: [
                  SolverHeader(
                    title: widget.title,
                    progress: _headerLine(),
                    height: _headerHeight,
                  ),
                  // The coach, where the player's hand does not cover it.
                  SizedBox(
                    height: top,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: CoachSays(
                          title: about?.title ?? _title,
                          text: about?.text ?? _message,
                          mood: about == null ? _mood : CoachMood.normal,
                          mover: about?.mover ?? _puzzle.side,
                          movesInTurn: about == null && _lineOfMoves,
                          boxHeight: _saysHeight,
                          maxLines: 4,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: _promptHeight,
                    child: Center(
                      child: Text(
                        puzzlePrompt(
                          _puzzle,
                          found: done ? 0 : _run.foundMoves,
                        ),
                        key: const Key('puzzle-prompt'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Palette.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  PlayBoard(
                    key: const Key('puzzle-board'),
                    size: boardSize,
                    controller: _controller,
                    orientation: _puzzle.side,
                    onMove: _onMove,
                    shapes: _back == null ? _shapes : const {},
                  ),
                  SizedBox(
                    height: _contextHeight,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: PuzzleContext(puzzle: _puzzle, done: done),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!wide) SizedBox(height: _stepsHeight, child: _steps()),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.lg,
                      0,
                      Space.lg,
                      Space.lg + media.padding.bottom,
                    ),
                    child: SizedBox(
                      height: _buttonsHeight,
                      child: Row(
                        children: [
                          if (wide) _steps(),
                          Expanded(
                            child: done ? _doneButtons() : _helpButtons(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// "Puzzle 4 of 10", and in a theme how many of its puzzles are solved.
  String _headerLine() {
    final line = 'Puzzle ${_index + 1} of ${_puzzles.length}';
    final progress = widget.rounds?.progress();
    return progress == null
        ? line
        : '$line  ·  ${progress.solved} of ${progress.total} solved';
  }

  /// Back and forward through the moves so far, the opponent's too.
  Widget _steps() {
    final n = _back ?? _run.line.length;
    return StepArrows(
      name: 'puzzle',
      forwardName: 'forward',
      count: _run.line.length,
      shown: _back,
      label: n == 0 ? 'Start' : _lineGame.labelOf(n),
      onShow: _canLook ? _look : null,
    );
  }

  Widget _helpButtons() {
    final playing = _phase == _Phase.playing;
    return HelpButtons(
      height: _buttonsHeight,
      onHint: playing ? _hint : null,
      onSolution: playing ? _showSolution : null,
    );
  }

  Widget _doneButtons() => DoneButtons(
    height: _buttonsHeight,
    onOpenGame: _puzzle.pgn != null && _puzzle.ply != null ? _openGame : null,
    canAnalyze: EngineScope.maybeOf(context) != null,
    onAnalyze: _showing ? null : _analyze,
    onNext: _next,
    last: _index + 1 >= _puzzles.length,
  );

  Widget _summary() {
    final rounds = widget.rounds;
    if (rounds == null) {
      return SessionSummary(
        solved: _solved,
        clean: _clean,
        total: _puzzles.length,
        doneLabel: widget.doneLabel,
        onMore: _nextBatch.isEmpty ? null : () => _startRound(_nextBatch),
      );
    }
    return RoundSummary(
      rounds: rounds,
      title: widget.title,
      round: _round,
      clean: _clean,
      total: _puzzles.length,
      next: _nextBatch,
      practised: _practised,
      onStart: _startRound,
    );
  }
}
