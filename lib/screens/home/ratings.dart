import 'package:material_ui/material_ui.dart';

import '../../models/chesscom_stats.dart';
import '../../theme.dart';
import '../../widgets/motion.dart';
import '../../widgets/time_control_icons.dart';
import '../../widgets/skeleton.dart';
import '../time_class_summary_screen.dart';
import '../../look.dart';
import '../../widgets/look_card.dart';
import 'home_controller.dart';
import 'home_section_title.dart';

class Ratings extends StatelessWidget {
  const Ratings({super.key, required this.stats});

  final Loaded<ChessComStats> stats;

  @override
  Widget build(BuildContext context) {
    final s = stats.value;
    Widget tile(
      String keyName,
      TimeControlKind kind,
      String label,
      int? rating,
    ) {
      return Expanded(
        child: _RatingTile(
          key: Key('rating-$keyName'),
          kind: kind,
          label: label,
          rating: rating,
          loading: stats.isLoading,
          onTap: () => openTimeClassSummary(context, kind, stats: s),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const HomeSectionTitle('Your ratings'),
        Row(
          children: [
            tile('rapid', TimeControlKind.rapid, 'Rapid', s?.rapid),
            SizedBox(width: Space.sm),
            tile('blitz', TimeControlKind.blitz, 'Blitz', s?.blitz),
            SizedBox(width: Space.sm),
            tile('bullet', TimeControlKind.bullet, 'Bullet', s?.bullet),
          ],
        ),
      ],
    );
  }
}

class _RatingTile extends StatelessWidget {
  const _RatingTile({
    super.key,
    required this.kind,
    required this.label,
    required this.rating,
    required this.loading,
    required this.onTap,
  });

  final TimeControlKind kind;
  final String label;
  final int? rating;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressScale(
      child: LookCard(
        color: look.tiles[kind.index % 3],
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('tile-${kind.name}'),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: Space.lg),
            child: _tileBody(theme),
          ),
        ),
      ),
    );
  }

  Widget _tileBody(ThemeData theme) {
    return Column(
      children: [
        TimeControlIcon(kind, size: 42),
        SizedBox(height: Space.sm),
        SizedBox(
          height: 26,
          child: Center(
            child: loading
                ? const Skeleton(width: 44, height: 18)
                : Text(
                    rating?.toString() ?? '-',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      fontFeatures: tabularFigures,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: Palette.textMuted,
            ),
          ],
        ),
      ],
    );
  }
}
