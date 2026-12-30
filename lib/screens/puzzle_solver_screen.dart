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
import '../puzzles/puzzle_theme.dart';
import '../theme.dart';
import '../widgets/board_screen_text.dart';
import '../widgets/board_theme.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/coach_says.dart';
import '../widgets/motion.dart';
import '../widgets/piece_style.dart';
import '../widgets/san_text.dart';
import 'game_viewer.dart';
import 'open_game.dart';
import '../look.dart';
import '../widgets/board_frame.dart';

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
      game: _gameData(_run.position, interactive: true),
    );
    _message = _promptCoach();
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

  GameData _gameData(Position pos, {Move? last, required bool interactive}) {
    final side = _puzzle.side;
    return GameData(
      fen: pos.fen,
      playerSide: interactive
          ? (side == Side.white ? PlayerSide.white : PlayerSide.black)
          : PlayerSide.none,
      sideToMove: pos.turn,
      validMoves: makeLegalMoves(pos),
      lastMove: last,
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  void _show(
    Position pos, {
    Move? last,
    required bool interactive,
    bool animate = true,
  }) {
    _controller.updatePosition(
      _gameData(pos, last: last, interactive: interactive),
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

  static String _stepLabel(ParsedGame game, int n) =>
      '${game.moveNumberOf(n)}${game.moverOf(n) == Side.white ? '.' : '...'} '
      '${game.plies[n - 1].san}';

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
            instead: wanted == null ? null : before.makeSan(wanted).$2,
          );
        } else {
          _wrong(move);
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

  void _wrong(Move move) {
    HapticFeedback.heavyImpact();
    _run.wrongMoves++;
    _wrongInARow++;
    _show(_run.position, interactive: true, animate: false);
    setState(() {
      _phase = _Phase.playing;
      _lineOfMoves = false;
      _mood = CoachMood.worried;
      _title = 'Not that one';
      _message =
          _sameAsInGame(move) ??
          switch (_wrongInARow) {
            1 => 'Look again.',
            2 => 'Still not it. A hint can point you the right way.',
            _ => 'You can also see the solution and try the next one.',
          };
    });
  }

  /// [instead]: the move the puzzle asked for, when another good one was
  /// played.
  void _finishSolved({String? instead}) {
    HapticFeedback.mediumImpact();
    final puzzle = _puzzle;
    final clean = _run.clean;
    _solved++;
    if (clean) _clean++;
    _record(solved: true, clean: clean);

    final best = sanForUci(puzzle.fen, puzzle.solution.first) ?? '';
    final String text;
    if (instead != null) {
      final reason = _reason;
      text = reason != null && reason.concrete
          ? [
              'That works too.',
              reason.problem(you: puzzle.side),
              if (reason.wins != null) ?reason.better(you: puzzle.side),
            ].join(' ')
          : 'That works too. The engine\'s pick was $instead.';
    } else {
      text = _why(puzzle, best);
    }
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
    if (move.uci != _puzzle.playedUci) return null;
    final reason = _reason;
    if (reason == null || (reason.loses == null && reason.matedIn == null)) {
      return 'That is what you played in the game. Look for something better.';
    }
    return 'You played that in the game. '
        '${reason.problem(you: _puzzle.side)}';
  }

  /// Plays the next moves of the engine's line, when the point of the solution
  /// only shows a few moves later. They can be stepped through afterwards.
  Future<void> _playFollowUp() async {
    if (_puzzle.mateIn != null) return;
    final moves = _reason?.followUp ?? const <String>[];
    if (moves.isEmpty) return;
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
        ?reason.better(you: puzzle.side),
      ].join(' ');
    }
    // A library puzzle ends when its point is made.
    final wins = winsBy(
      Chess.fromSetup(Setup.parseFen(puzzle.fen)),
      puzzle.solution,
      puzzle.side,
    );
    if (wins != null) return '$san wins ${wins.what(atOnce: wins.plies == 1)}.';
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
                dest: expected.to,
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
      _message = _promptCoach();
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

  // --- Words ---

  /// What the coach says about the step being looked back at.
  ({String title, String text, Side mover}) _aboutStep(int n) {
    if (_phase == _Phase.playing) {
      return (
        title: 'Looking back',
        text: 'Go forward to the latest move to play on.',
        mover: _puzzle.side,
      );
    }
    if (n == 0) {
      return (
        title: 'The start',
        text: 'This is the position you had to solve.',
        mover: _puzzle.side,
      );
    }
    final game = _lineGame;
    final mover = game.moverOf(n);
    final said = MoveCaptioner(you: _puzzle.side)
        .purposeOnly(
          fenBefore: game.fenBefore(n),
          uci: game.plies[n - 1].move.uci,
          mover: mover,
        )
        ?.text;
    return (
      title: _stepLabel(game, n),
      text:
          said ??
          (mover == _puzzle.side ? 'Your move.' : "Your opponent's reply."),
      mover: mover,
    );
  }

  String _promptCoach() {
    final p = _puzzle;
    if (p.mateIn != null) {
      return p.mateIn == 1
          ? 'Find the checkmate.'
          : 'Find the way to checkmate in ${p.mateIn}.';
    }
    return 'Find the best move.';
  }

  String get _sideText =>
      _puzzle.side == Side.white ? 'White to move' : 'Black to move';

  String _moveLabel(int ply) => 'move ${(ply + 1) ~/ 2}';

  String _contextText() {
    final p = _puzzle;
    if (p.source != PuzzleSource.own) return '';
    final solved = _phase == _Phase.solved || _phase == _Phase.gaveUp;
    final who = p.opponent == null ? '' : ' vs ${p.opponent}';
    if (!solved) {
      return p.ply == null
          ? 'From one of your games'
          : 'From your game$who, ${_moveLabel(p.ply!)}';
    }
    final san = p.playedSan;
    final verdict = p.verdict;
    if (san == null) return 'This is where the game went wrong.';
    return 'In the game you played $san'
        '${verdict == null ? '' : ', a $verdict'}.';
  }

  // --- Build ---

  @override
  Widget build(BuildContext context) {
    if (_finished) return _summary(context);
    final theme = Theme.of(context);
    final done = _phase == _Phase.solved || _phase == _Phase.gaveUp;
    final media = MediaQuery.of(context);
    final about = _back == null ? null : _aboutStep(_back!);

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
                  _header(theme),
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
                        _promptLine(),
                        key: const Key('puzzle-prompt'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: Palette.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: pieceSetNotifier,
                    builder: (context, _) => SizedBox(
                      key: const Key('puzzle-board'),
                      width: boardSize,
                      height: boardSize,
                      child: BoardFrame(
                        size: boardSize,
                        builder: (inner) => Chessboard(
                          size: inner,
                          controller: _controller,
                          orientation: _puzzle.side,
                          onMove: _onMove,
                          shapes: _back == null ? _shapes : const {},
                          settings: ChessboardSettings(
                            colorScheme: knightBuddyBoard,
                            pieceAssets: pieceSetNotifier.value.assets,
                            enableCoordinates: true,
                            enablePremoves: false,
                            animationDuration: motionReduced(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 250),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: _contextHeight,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                        ),
                        child: _puzzle.source == PuzzleSource.library
                            ? _libraryContext(theme, done)
                            : SanText(
                                _contextText(),
                                mover: _puzzle.side,
                                textKey: const Key('puzzle-context'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Palette.textMuted,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (!wide)
                    SizedBox(height: _stepsHeight, child: _steps(theme)),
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
                          if (wide) _steps(theme),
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

  /// A library puzzle's rating, and, once it is over, what it was about (the
  /// themes would give the answer away before).
  Widget _libraryContext(ThemeData theme, bool done) {
    final rating = _puzzle.rating;
    final muted = theme.textTheme.bodySmall?.copyWith(color: Palette.textMuted);
    final label = Text(
      rating == null ? 'Library puzzle' : 'Rated $rating',
      key: const Key('puzzle-context'),
      style: muted,
    );
    if (!done) return label;
    final names = [
      for (final t in _puzzle.themes)
        if (PuzzleThemes.byName(t) != null) PuzzleThemes.byName(t)!,
    ].take(3).toList();
    return SingleChildScrollView(
      key: const Key('puzzle-themes'),
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          for (final t in names) ...[
            const SizedBox(width: Space.sm),
            Container(
              key: Key('puzzle-theme-${t.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: look.cardHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                t.label,
                style: TextStyle(
                  color: look.text,
                  fontSize: Type.caption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _promptLine() {
    final p = _puzzle;
    final what = p.mateIn == null
        ? 'find the best move'
        : (p.mateIn == 1 ? 'find checkmate' : 'find checkmate in ${p.mateIn}');
    return '$_sideText: $what';
  }

  /// "Puzzle 4 of 10", and in a theme how many of its puzzles are solved.
  String _headerLine() {
    final line = 'Puzzle ${_index + 1} of ${_puzzles.length}';
    final progress = widget.rounds?.progress();
    return progress == null
        ? line
        : '$line  ·  ${progress.solved} of ${progress.total} solved';
  }

  Widget _header(ThemeData theme) => SizedBox(
    height: _headerHeight,
    child: Row(
      children: [
        IconButton(
          key: const Key('puzzle-close'),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                _headerLine(),
                key: const Key('puzzle-title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Palette.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );

  /// Back and forward through the moves so far, the opponent's too.
  Widget _steps(ThemeData theme) {
    final all = _run.line.length;
    final n = _back ?? all;
    Widget step(String key, String tip, IconData icon, int to, bool on) =>
        IconButton(
          key: Key(key),
          tooltip: tip,
          onPressed: on && _canLook ? () => _look(to) : null,
          icon: Icon(icon),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        step('puzzle-first', 'Start', Icons.first_page_rounded, 0, n > 0),
        step('puzzle-prev', 'Back', Icons.chevron_left_rounded, n - 1, n > 0),
        SizedBox(
          width: 104,
          child: Text(
            n == 0 ? 'Start' : _stepLabel(_lineGame, n),
            key: const Key('puzzle-step'),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _back == null ? Palette.textMuted : Palette.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        step(
          'puzzle-forward',
          'Forward',
          Icons.chevron_right_rounded,
          n + 1,
          n < all,
        ),
        step(
          'puzzle-last',
          'Latest move',
          Icons.last_page_rounded,
          all,
          n < all,
        ),
      ],
    );
  }

  Widget _helpButtons() {
    final busy = _phase != _Phase.playing;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('puzzle-hint'),
            onPressed: busy ? null : _hint,
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
            label: const Text('Hint'),
            style: _outlined,
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('puzzle-solution'),
            onPressed: busy ? null : _showSolution,
            icon: const Icon(Icons.visibility_outlined, size: 20),
            label: const Text('Show solution'),
            style: _outlined,
          ),
        ),
      ],
    );
  }

  Widget _doneButtons() {
    final last = _index + 1 >= _puzzles.length;
    final canOpen = _puzzle.pgn != null && _puzzle.ply != null;
    final canAnalyze = EngineScope.maybeOf(context) != null;
    final slim = _outlined.copyWith(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: Space.sm),
      ),
    );
    Widget fit(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text));
    return Row(
      children: [
        if (canOpen) ...[
          Expanded(
            flex: 3,
            child: Tooltip(
              message: 'See the game this came from',
              child: OutlinedButton(
                key: const Key('puzzle-open-game'),
                onPressed: _openGame,
                style: slim,
                child: fit('See game'),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
        ],
        if (canAnalyze) ...[
          Expanded(
            flex: 3,
            child: OutlinedButton(
              key: const Key('puzzle-analyze'),
              onPressed: _showing ? null : _analyze,
              style: slim,
              child: fit('Analyze'),
            ),
          ),
          const SizedBox(width: Space.sm),
        ],
        Expanded(
          flex: 4,
          child: FilledButton(
            key: const Key('puzzle-next'),
            onPressed: _next,
            style: FilledButton.styleFrom(
              backgroundColor: Brand.green,
              foregroundColor: Brand.onGreen,
              minimumSize: const Size.fromHeight(_buttonsHeight),
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              shape: look.buttonShape,
              textStyle: TextStyle(
                fontFamily: fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: fit(last ? 'Finish' : 'Next puzzle'),
          ),
        ),
      ],
    );
  }

  ButtonStyle get _outlined => OutlinedButton.styleFrom(
    foregroundColor: Palette.text,
    minimumSize: const Size.fromHeight(_buttonsHeight),
    side: BorderSide(color: look.line),
    shape: look.buttonShape,
    textStyle: TextStyle(
      fontFamily: fontFamily,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
  );

  String _summaryText(int total) {
    final base = 'You solved $_solved of $total';
    if (_clean == 0) return '$base.';
    if (_clean == _solved) return '$base without any help.';
    return '$base, $_clean of them without help.';
  }

  /// The summary of one round of a library theme: how it went, how far the
  /// theme is, and what comes next (another round, or the theme is used up).
  Widget _roundSummary(BuildContext context) {
    final theme = Theme.of(context);
    final rounds = widget.rounds!;
    final total = _puzzles.length;
    final ratio = total == 0 ? 0.0 : _clean / total;
    final mood = ratio >= 0.8
        ? CoachMood.celebrating
        : ratio >= 0.5
        ? CoachMood.normal
        : CoachMood.thinking;
    final progress = rounds.progress();
    final more = _nextBatch;
    final exhausted = more.isEmpty;
    final again = exhausted
        ? rounds.again(_practised, rounds.size)
        : const <Puzzle>[];
    final needed = total - _clean;
    final muted = theme.textTheme.bodyLarge?.copyWith(color: Palette.textMuted);

    ButtonStyle filled() => FilledButton.styleFrom(
      backgroundColor: Brand.green,
      foregroundColor: Brand.onGreen,
      minimumSize: const Size(240, _buttonsHeight),
      shape: look.buttonShape,
      textStyle: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              key: const Key('round-summary'),
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CoachAvatar(size: 120, mood: mood),
                  const SizedBox(height: Space.lg),
                  Text(
                    'Round $_round done',
                    key: const Key('round-title'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    '$_clean of $total solved first try',
                    key: const Key('round-summary-text'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Palette.text,
                    ),
                  ),
                  if (needed > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.xs),
                      child: Text(
                        needed == 1
                            ? '1 needed a second look'
                            : '$needed needed a second look',
                        key: const Key('round-retried'),
                        textAlign: TextAlign.center,
                        style: muted,
                      ),
                    ),
                  const SizedBox(height: Space.md),
                  Text(
                    '${progress.solved} of ${progress.total} '
                    '${widget.title} puzzles solved',
                    key: const Key('round-progress'),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  if (exhausted) ...[
                    const SizedBox(height: Space.sm),
                    Text(
                      rounds.exhaustedText,
                      key: const Key('round-exhausted'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Palette.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: Space.xl),
                  if (!exhausted) ...[
                    FilledButton(
                      key: const Key('round-next'),
                      onPressed: () => _startRound(more),
                      style: filled(),
                      child: Text('Next ${more.length}'),
                    ),
                    const SizedBox(height: Space.sm),
                    TextButton(
                      key: const Key('round-stop'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Stop'),
                    ),
                  ] else ...[
                    if (again.isNotEmpty) ...[
                      FilledButton(
                        key: const Key('round-practise'),
                        onPressed: () => _startRound(again, practice: true),
                        style: filled(),
                        child: const Text('Practice again'),
                      ),
                      const SizedBox(height: Space.sm),
                    ],
                    OutlinedButton(
                      key: const Key('round-other-level'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: _outlined.copyWith(
                        minimumSize: const WidgetStatePropertyAll(
                          Size(240, _buttonsHeight),
                        ),
                      ),
                      child: const Text('Try another level'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    if (widget.rounds != null) return _roundSummary(context);
    final theme = Theme.of(context);
    final total = _puzzles.length;
    final mood = _solved == 0 ? CoachMood.normal : CoachMood.celebrating;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            key: const Key('puzzle-summary'),
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CoachAvatar(size: 132, mood: mood),
                const SizedBox(height: Space.xl),
                Text(
                  'Session done',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  _summaryText(total),
                  key: const Key('puzzle-summary-text'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  'The ones you struggled with will come back sooner.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
                const SizedBox(height: Space.xl),
                FilledButton(
                  key: const Key('puzzle-done'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: Brand.green,
                    foregroundColor: Brand.onGreen,
                    minimumSize: const Size(220, _buttonsHeight),
                    shape: look.buttonShape,
                  ),
                  child: Text(widget.doneLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
