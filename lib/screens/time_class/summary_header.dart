import 'package:material_ui/material_ui.dart';

import '../../learning/summary_stats.dart';
import '../../theme.dart';
import '../../widgets/motion.dart';
import '../../widgets/time_control_icons.dart';
import 'summary_parts.dart';

/// Rapid | Blitz | Bullet, switching in place.
class KindSwitcher extends StatelessWidget {
  const KindSwitcher({super.key, required this.kind, required this.onChanged});

  final TimeControlKind kind;
  final ValueChanged<TimeControlKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        for (final k in TimeControlKind.values) ...[
          if (k != TimeControlKind.values.first)
            const SizedBox(width: Space.sm),
          Expanded(
            child: Semantics(
              button: true,
              selected: k == kind,
              label: timeClassTitle(k),
              child: GestureDetector(
                key: Key('summary-tab-${k.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(k),
                child: AnimatedContainer(
                  duration: motionReduced(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  decoration: BoxDecoration(
                    color: k == kind
                        ? Brand.green
                        : theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(Radii.card),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TimeControlIcon(k, size: 22),
                      const SizedBox(width: Space.sm),
                      Flexible(
                        child: Text(
                          timeClassTitle(k),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: k == kind ? Brand.onGreen : Palette.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The class, its current rating, and the period chips.
class SummaryHeader extends StatelessWidget {
  const SummaryHeader({
    super.key,
    required this.kind,
    required this.rating,
    required this.period,
    required this.onPeriod,
  });

  final TimeControlKind kind;
  final int? rating;
  final SummaryPeriod period;
  final ValueChanged<SummaryPeriod> onPeriod;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TimeControlIcon(kind, size: 44),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    timeClassTitle(kind),
                    key: const Key('summary-title'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    rating == null ? 'No rating yet' : 'Rating $rating',
                    key: const Key('summary-rating'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Palette.textMuted,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final p in SummaryPeriod.values)
              ChoiceChip(
                key: Key('summary-period-${p.name}'),
                label: Text(p.label),
                selected: p == period,
                showCheckmark: false,
                selectedColor: Brand.green,
                labelStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: Type.caption + 1,
                  fontWeight: FontWeight.w600,
                  color: p == period ? Brand.onGreen : Palette.text,
                ),
                side: BorderSide.none,
                backgroundColor: theme.colorScheme.surfaceContainer,
                onSelected: (_) => onPeriod(p),
              ),
          ],
        ),
      ],
    );
  }
}
