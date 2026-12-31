import 'package:material_ui/material_ui.dart';

import '../look.dart';
import '../theme.dart';

/// A card with a small title in capitals, and room for something next to it.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    title!.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Palette.textMuted,
                      letterSpacing: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: Space.md),
          ],
          child,
        ],
      ),
    );
  }
}
