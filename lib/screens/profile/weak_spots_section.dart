import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/game_takeaway.dart' show Lesson;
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
    final habits = [for (final t in top) Lesson.against(t.tag)?.habit];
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
                  _row(
                    context,
                    top[i],
                    // One habit can help against two of them: said once.
                    habit: habits.indexOf(habits[i]) == i ? habits[i] : null,
                    onTap: practice?.call(top[i].tag),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _row(
    BuildContext context,
    TagCount spot, {
    required String? habit,
    required VoidCallback? onTap,
  }) {
    final row = StatBarRow(
      key: Key('profile-tag-${spot.tag.name}'),
      label: spot.tag.label,
      detail: [spot.tag.explanation, ?habit].join('\n'),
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
