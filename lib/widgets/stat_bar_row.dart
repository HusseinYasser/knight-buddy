import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'motion.dart';

/// One line of the profile: a label, how many times it happened, a short
/// explanation under it and a green bar for the share of the whole.
class StatBarRow extends StatelessWidget {
  const StatBarRow({
    super.key,
    required this.label,
    required this.count,
    required this.fraction,
    this.detail,
    this.compact = false,
  });

  final String label;
  final String? detail;
  final int count;

  /// How full the bar is, in [0, 1].
  final double fraction;

  /// Smaller type and tighter spacing, for the card on Home.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = motionReduced(context);
    final value = fraction.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (compact
                            ? theme.textTheme.bodyMedium
                            : theme.textTheme.titleSmall)
                        ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: Space.sm),
            Text(
              count == 1 ? '1 time' : '$count times',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
        if (detail != null) ...[
          const SizedBox(height: 2),
          Text(
            detail!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
        SizedBox(height: compact ? Space.xs + 2 : Space.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: compact ? 6 : 8,
            color: Surfaces.page,
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value),
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FractionallySizedBox(
                widthFactor: v == 0 ? 0 : v.clamp(0.04, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Brand.green, Brand.greenBright],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
