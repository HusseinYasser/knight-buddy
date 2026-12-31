import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../theme.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/skeleton.dart';
import '../../look.dart';

class EmptyProfileCard extends StatelessWidget {
  const EmptyProfileCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard(
      key: const Key('profile-empty'),
      child: Column(
        children: [
          const CoachAvatar(size: 96),
          const SizedBox(height: Space.md),
          Text(
            'Nothing here yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Open a game and let it finish analyzing, or analyze your recent '
            'games below. I will start to spot what you keep missing.',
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

class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    key: const Key('profile-loading'),
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(Space.lg),
    children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(height: Space.md),
        Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: ShapeDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            shape: look.cardShape,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Skeleton(width: 120, height: 12),
              SizedBox(height: Space.md),
              Skeleton(height: 16),
              SizedBox(height: Space.sm),
              Skeleton(width: 220, height: 12),
              SizedBox(height: Space.md),
              Skeleton(height: 8),
            ],
          ),
        ),
      ],
    ],
  );
}
