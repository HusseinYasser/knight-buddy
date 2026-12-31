import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/time_control_icons.dart';
import '../more/connect_button.dart';
import 'summary_parts.dart';

class EmptyClass extends StatelessWidget {
  const EmptyClass({super.key, required this.kind});

  final TimeControlKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      key: const Key('summary-empty-class'),
      child: Column(
        children: [
          const CoachAvatar(size: 96),
          const SizedBox(height: Space.md),
          Text(
            'No ${timeClassTitle(kind).toLowerCase()} games yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Play some ${timeClassTitle(kind).toLowerCase()} games on chess.com, '
            'or pick another period. They show up here after the next '
            'refresh.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class NoAccount extends StatelessWidget {
  const NoAccount({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: const Key('summary-no-account'),
      padding: const EdgeInsets.all(Space.xl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CoachAvatar(size: 110),
            const SizedBox(height: Space.lg),
            Text(
              'Connect your chess.com account',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'The summaries are built from your own games. Connect your '
              'account to see them.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Palette.textMuted,
              ),
            ),
            const SizedBox(height: Space.lg),
            const ConnectButton(key: Key('summary-connect')),
          ],
        ),
      ),
    );
  }
}

class SummarySkeleton extends StatelessWidget {
  const SummarySkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    key: const Key('summary-skeleton'),
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(Space.lg),
    children: [
      Skeleton(height: 48, radius: Radii.card),
      SizedBox(height: Space.lg),
      Skeleton(height: 44, width: 180),
      SizedBox(height: Space.lg),
      Skeleton(height: 190, radius: Radii.card),
      SizedBox(height: Space.md),
      Skeleton(height: 230, radius: Radii.card),
      SizedBox(height: Space.md),
      Skeleton(height: 260, radius: Radii.card),
    ],
  );
}
