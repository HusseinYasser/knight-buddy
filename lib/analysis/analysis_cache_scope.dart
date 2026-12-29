import 'package:flutter/widgets.dart';

import 'analysis_cache.dart';

/// Makes the [AnalysisCache] available to the screens. Screens built on their
/// own in tests have no scope, and then simply analyse every time.
class AnalysisCacheScope extends InheritedWidget {
  const AnalysisCacheScope({
    super.key,
    required this.cache,
    required super.child,
  });

  final AnalysisCache cache;

  static AnalysisCache? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnalysisCacheScope>()?.cache;

  @override
  bool updateShouldNotify(AnalysisCacheScope old) => cache != old.cache;
}
