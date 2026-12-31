import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/skeleton.dart';
import '../../look.dart';

class LibraryLoading extends StatelessWidget {
  const LibraryLoading({super.key});

  @override
  Widget build(BuildContext context) => Column(
    key: Key('library-loading'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Skeleton(width: 150, height: 14),
      SizedBox(height: Space.md),
      Skeleton(height: 84, radius: Radii.card),
      SizedBox(height: Space.sm),
      Skeleton(height: 84, radius: Radii.card),
      SizedBox(height: Space.sm),
      Skeleton(height: 84, radius: Radii.card),
    ],
  );
}

class LibraryError extends StatelessWidget {
  const LibraryError({super.key, required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('library-error'),
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        children: [
          Icon(
            Icons.extension_off_outlined,
            size: 36,
            color: Palette.textMuted,
          ),
          const SizedBox(height: Space.md),
          Text(
            'The puzzle library did not load',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            '$message Your own puzzles above still work.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          const SizedBox(height: Space.md),
          OutlinedButton(
            key: const Key('library-retry'),
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
