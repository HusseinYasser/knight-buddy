import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../learning/profile_stats.dart';
import '../../theme.dart';
import '../../widgets/stat_bar_row.dart';

class PhaseCard extends StatelessWidget {
  const PhaseCard({super.key, required this.stats});

  final ProfileStats stats;

  @override
  Widget build(BuildContext context) => SectionCard(
    key: const Key('profile-phases'),
    title: 'By phase of the game',
    child: Column(
      children: [
        for (var i = 0; i < stats.phases.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.lg),
          StatBarRow(
            key: Key('profile-phase-${stats.phases[i].phase.name}'),
            label: stats.phases[i].phase.label,
            detail: stats.phases[i].phase.hint,
            count: stats.phases[i].count,
            fraction: stats.phases[i].share,
          ),
        ],
      ],
    ),
  );
}
