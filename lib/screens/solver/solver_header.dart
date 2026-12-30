import 'package:material_ui/material_ui.dart';

import '../../theme.dart';

/// The top of the puzzle screen: a way out, the title and how far the round is.
class SolverHeader extends StatelessWidget {
  const SolverHeader({
    super.key,
    required this.title,
    required this.progress,
    required this.height,
  });

  final String title;
  final String progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: height,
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
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  progress,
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
  }
}
