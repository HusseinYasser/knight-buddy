import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/mistake_tag.dart';
import '../../learning/profile_stats.dart';
import '../../theme.dart';
import '../../widgets/stat_bar_row.dart';

class WeakSpotsSection extends StatelessWidget {
  const WeakSpotsSection({super.key, required this.stats, this.practice});

  final ProfileStats stats;

  /// What practises a weak spot, or null when there are no puzzles for it.
  final VoidCallback? Function(MistakeTag tag)? practice;

  @override
  Widget build(BuildContext context) {
    final top = stats.top(5);
    return SectionCard(
      key: const Key('profile-weak-spots'),
      title: 'Top weak spots',
      child: top.isEmpty
          ? Text(
              'Nothing yet. Every mistake, blunder or miss you make is '
              'counted here.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Palette.textMuted),
            )
          : Column(
              children: [
                for (var i = 0; i < top.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.lg),
                  _row(context, top[i], practice?.call(top[i].tag)),
                ],
              ],
            ),
    );
  }

  Widget _row(BuildContext context, TagCount spot, VoidCallback? onTap) {
    final row = StatBarRow(
      key: Key('profile-tag-${spot.tag.name}'),
      label: spot.tag.label,
      detail: spot.tag.explanation,
      count: spot.count,
      fraction: spot.share,
    );
    if (onTap == null) return row;
    return InkWell(
      key: Key('practice-${spot.tag.name}'),
      borderRadius: BorderRadius.circular(Radii.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row,
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Text(
                'Practice this',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Brand.greenBright,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: Brand.greenBright,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
