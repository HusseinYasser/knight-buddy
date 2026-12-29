import 'package:flutter/widgets.dart';

import 'uci_engine.dart';

/// Makes the engine starter available to the widget tree so screens don't
/// depend on a concrete backend (and tests can swap in a fake).
class EngineScope extends InheritedWidget {
  const EngineScope({
    super.key,
    required this.startEngine,
    required super.child,
  });

  final Future<UciEngine> Function() startEngine;

  static Future<UciEngine> Function() of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<EngineScope>();
    assert(scope != null, 'No EngineScope above this widget');
    return scope!.startEngine;
  }

  /// Null when there is no scope (screens built on their own in tests).
  static Future<UciEngine> Function()? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EngineScope>()?.startEngine;

  @override
  bool updateShouldNotify(EngineScope old) => startEngine != old.startEngine;
}
