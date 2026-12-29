import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'uci_engine.dart';

/// Runs a Stockfish executable as a child process. Used on desktop for
/// development, where the mobile FFI build isn't available.
///
/// Install on Ubuntu/Pop!_OS with `sudo apt install stockfish`, or point the
/// `STOCKFISH_PATH` environment variable at a binary.
class ProcessEngine implements UciEngine {
  ProcessEngine._(this._process) {
    _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_output.add, onDone: _output.close);
    // Drain stderr so the child never blocks on a full pipe.
    _process.stderr.drain<void>();
  }

  static const _candidates = [
    '/usr/games/stockfish',
    '/usr/bin/stockfish',
    '/usr/local/bin/stockfish',
    '/opt/homebrew/bin/stockfish',
  ];

  final Process _process;
  final _output = StreamController<String>.broadcast();
  bool _disposed = false;

  static Future<ProcessEngine> start({String? executable}) async {
    final path = executable ?? _findExecutable();
    if (path == null) {
      throw const EngineException(
        'Stockfish not found. On Linux run: sudo apt install stockfish '
        '(or set STOCKFISH_PATH).',
      );
    }
    try {
      return ProcessEngine._(await Process.start(path, const []));
    } on ProcessException catch (e) {
      throw EngineException('Could not start Stockfish at $path: ${e.message}');
    }
  }

  static String? _findExecutable() {
    final fromEnv = Platform.environment['STOCKFISH_PATH'];
    if (fromEnv != null && File(fromEnv).existsSync()) return fromEnv;
    final pathDirs = (Platform.environment['PATH'] ?? '').split(':');
    for (final dir in pathDirs.where((d) => d.isNotEmpty)) {
      final f = File('$dir/stockfish');
      if (f.existsSync()) return f.path;
    }
    for (final c in _candidates) {
      if (File(c).existsSync()) return c;
    }
    return null;
  }

  @override
  Stream<String> get output => _output.stream;

  @override
  void send(String command) {
    if (_disposed) return;
    _process.stdin.writeln(command);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _process.stdin.writeln('quit');
    await _process.stdin.close();
    await _process.exitCode.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _process.kill();
        return -1;
      },
    );
  }
}
