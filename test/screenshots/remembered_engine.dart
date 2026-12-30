import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:knight_buddy/engine/uci_engine.dart';

/// Real Stockfish answers, kept in a file so the pictures can be taken again
/// without Stockfish and always look the same.
///
/// A question that is not in the file is put to the `stockfish` program on
/// this computer (`sudo apt install stockfish`), and [save] keeps the answer.
class EngineAnswers {
  EngineAnswers(this._file) {
    if (_file.existsSync()) {
      final json = utf8.decode(gzip.decode(_file.readAsBytesSync()));
      _answers.addAll((jsonDecode(json) as Map).cast<String, String>());
    }
  }

  final File _file;
  final _answers = <String, String>{};
  bool _changed = false;

  List<String> ask(String fen, int multiPv, String go) {
    // The long list of allowed moves says no more than "another move".
    final short = go.replaceFirst(RegExp(r' searchmoves .*'), ' other');
    return _answers
        .putIfAbsent('$fen|$multiPv|$short', () {
          _changed = true;
          return _askStockfish(fen, multiPv, go);
        })
        .split('\n');
  }

  /// Runs Stockfish and waits for it: a widget test cannot wait for a process
  /// that runs beside it.
  static String _askStockfish(String fen, int multiPv, String go) {
    final dir = Directory.systemTemp.createTempSync('stockfish');
    try {
      final questions = File('${dir.path}/in')
        ..writeAsStringSync(
          'setoption name Hash value 64\n'
          'setoption name MultiPV value $multiPv\n'
          'position fen $fen\n$go\n',
        );
      final out = '${dir.path}/out';
      // Stockfish stops thinking when its input ends, so keep that open.
      final run = Process.runSync('sh', [
        '-c',
        r'''touch "$2"; { cat "$1"; i=0; while [ $i -lt 1200 ] && ! grep -q '^bestmove' "$2"; do sleep 0.05; i=$((i+1)); done; } | "${STOCKFISH_PATH:-stockfish}" > "$2"''',
        'sh',
        questions.path,
        out,
      ]);
      final lines = File(out).readAsLinesSync();
      final best = lines.where((l) => l.startsWith('bestmove'));
      if (best.isEmpty) {
        throw StateError(
          'A new position needs Stockfish: sudo apt install stockfish\n'
          '${run.stderr}',
        );
      }
      // Only the last word on each line of play, and no more of it than is
      // ever used.
      final last = <String, String>{};
      for (final l in lines.where((l) => l.contains(' pv '))) {
        String part(String p) => RegExp(p).firstMatch(l)?.group(0) ?? '';
        last[part(r'multipv \d+')] =
            'info ${part(r'depth \d+')} ${part(r'multipv \d+')} '
            '${part(r'score (cp|mate) -?\d+')} ${part(r'pv( [a-h]\S+){1,7}')}';
      }
      return [...last.values, best.first].join('\n');
    } finally {
      dir.deleteSync(recursive: true);
    }
  }

  void save() {
    if (!_changed) return;
    final sorted = {
      for (final k in _answers.keys.toList()..sort()) k: _answers[k],
    };
    _file.writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode(sorted))));
  }
}

/// An engine that speaks UCI and gives the [answers].
class RememberedEngine implements UciEngine {
  RememberedEngine(this.answers);

  final EngineAnswers answers;
  final _out = StreamController<String>.broadcast();
  String _fen = '';
  int _multiPv = 1;

  void _say(List<String> lines) => scheduleMicrotask(() {
    for (final l in lines) {
      if (!_out.isClosed) _out.add(l);
    }
  });

  @override
  Stream<String> get output => _out.stream;

  @override
  void send(String command) {
    if (command == 'uci') {
      _say(['uciok']);
    } else if (command == 'isready') {
      _say(['readyok']);
    } else if (command.startsWith('setoption name MultiPV value ')) {
      _multiPv = int.parse(command.split(' ').last);
    } else if (command.startsWith('position fen ')) {
      _fen = command.substring('position fen '.length);
    } else if (command.startsWith('go ')) {
      _say(answers.ask(_fen, _multiPv, command));
    }
  }

  @override
  Future<void> dispose() => _out.close();
}
