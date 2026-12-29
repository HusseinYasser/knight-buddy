import 'dart:io';

import 'ffi_engine.dart';
import 'process_engine.dart';
import 'uci_engine.dart';

/// Starts the right engine backend for this platform:
/// bundled Stockfish via FFI on Android/iOS, a local `stockfish` process on
/// desktop (development only).
Future<UciEngine> startPlatformEngine() {
  if (Platform.isAndroid || Platform.isIOS) return FfiEngine.start();
  return ProcessEngine.start();
}
