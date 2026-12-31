import 'package:material_ui/material_ui.dart';

import '../../analysis/explore_controller.dart';
import '../../analysis/game_analysis_controller.dart';
import '../../theme.dart';

/// A slim progress line while the engine is working, or its error. Nothing
/// when everything is analyzed.
class AnalysisStatusLine extends StatelessWidget {
  const AnalysisStatusLine({super.key, required this.controller});

  final GameAnalysisController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (controller.status == AnalysisStatus.failed) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Text(
          controller.error ?? 'Engine error',
          key: const Key('analysis-error'),
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.colorScheme.error),
        ),
      );
    }
    if (controller.status != AnalysisStatus.running) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 160,
              child: LinearProgressIndicator(
                key: const Key('analysis-progress'),
                value: controller.progress,
                minHeight: 3,
              ),
            ),
            const SizedBox(width: Space.sm),
            Text(
              'Analyzing ${controller.completed}/${controller.total}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In a line: a quiet "Engine thinking..." while the engine looks at the
/// position, or why there is no engine. Nothing otherwise.
class ExploreStatusLine extends StatelessWidget {
  const ExploreStatusLine({super.key, required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(color: Palette.textMuted);
    if (controller.engineError != null) {
      return Text(
        'Engine not available',
        key: const Key('explore-engine-error'),
        style: style,
      );
    }
    final e = controller.eval;
    if (!controller.thinking && (e?.depth ?? 0) == 0) {
      return const SizedBox.shrink();
    }
    return Row(
      key: const Key('explore-status'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (controller.thinking) ...[
          const SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          const SizedBox(width: Space.sm),
        ],
        Text(
          controller.thinking
              ? 'Engine thinking...'
              : 'Engine depth ${e!.depth}',
          style: style?.copyWith(fontFeatures: tabularFigures),
        ),
      ],
    );
  }
}
