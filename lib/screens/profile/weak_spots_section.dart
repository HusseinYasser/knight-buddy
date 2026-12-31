import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/game_takeaway.dart' show Lesson;
import '../../learning/profile_stats.dart';
import '../../theme.dart';
import '../../widgets/stat_bar_row.dart';

class WeakSpotsSection extends StatelessWidget {
  const WeakSpotsSection({super.key, required this.stats});

  final ProfileStats stats;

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
                  StatBarRow(
                    key: Key('profile-tag-${top[i].tag.name}'),
                    label: top[i].tag.label,
                    detail: [
                      top[i].tag.explanation,
                      // One habit can help against two of them: said once.
                      if (habits.indexOf(habits[i]) == i) ?habits[i],
                    ].join('\n'),
                    count: top[i].count,
                    fraction: top[i].share,
                  ),
                ],
              ],
            ),
    );
  }
}
