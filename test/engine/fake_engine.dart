import 'dart:async';

import 'package:knight_buddy/engine/uci_engine.dart';

/// A scripted UCI engine for tests. Answers the handshake automatically and
/// replies to `go` with whatever [onGo] returns for the current position.
class FakeEngine implements UciEngine {
  FakeEngine({required this.onGo, this.answerGo = true, this.beforeGo});

  /// Lines to print for `go`, given the FEN most recently set by `position`.
  final List<String> Function(String fen) onGo;

  /// When false the engine never answers `go` (to test timeouts).
  final bool answerGo;

  /// If set, `go` is only answered after this future completes.
  final Future<void> Function()? beforeGo;

  final sent = <String>[];
  final _out = StreamController<String>.broadcast();
  String _fen = '';
  bool disposed = false;

  void _emit(Iterable<String> lines) {
    scheduleMicrotask(() {
      for (final l in lines) {
        if (!_out.isClosed) _out.add(l);
      }
    });
  }

  @override
  Stream<String> get output => _out.stream;

  @override
  void send(String command) {
    sent.add(command);
    if (command == 'uci') {
      _emit(['id name Fake', 'uciok']);
    } else if (command == 'isready') {
      _emit(['readyok']);
    } else if (command.startsWith('position fen ')) {
      _fen = command.substring('position fen '.length);
    } else if (command.startsWith('go ') && answerGo) {
      final fen = _fen;
      final gate = beforeGo;
      if (gate == null) {
        _emit(onGo(fen));
      } else {
        gate().then((_) => _emit(onGo(fen)));
      }
    }
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _out.close();
  }
}

/// An engine that likes every position by +0.34 for the side to move and
/// recommends e2e4 (a legal move only in the start position, which is fine
/// for tests that look at the first position).
FakeEngine likeableEngine({Future<void> Function()? beforeGo, int cp = 34}) =>
    FakeEngine(
      beforeGo: beforeGo,
      onGo: (_) => [
        'info depth 8 multipv 1 score cp $cp pv e2e4 e7e5',
        'bestmove e2e4 ponder e7e5',
      ],
    );
