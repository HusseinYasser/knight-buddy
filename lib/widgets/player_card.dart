import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'player_avatar.dart';

/// A player's avatar, name, title and rating, shown above or below the board.
class PlayerCard extends StatelessWidget {
  const PlayerCard({
    super.key,
    required this.name,
    this.rating,
    this.title,
    this.avatarUrl,
    this.captured,
    this.trailing,
  });

  final String name;
  final int? rating;

  /// `GM`, `IM`, ...
  final String? title;

  /// Network image; a placeholder shows when null or when loading fails.
  final String? avatarUrl;

  /// Optional row of captured pieces, drawn next to the name.
  final Widget? captured;

  /// Optional widget on the right edge of the row (a clock, a score...).
  final Widget? trailing;

  static const double avatarWidth = 48;
  static const double avatarHeight = 52;

  /// The whole row is as tall as the avatar.
  static const double height = avatarHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nameRow = Row(
      children: [
        if (title != null) ...[
          Container(
            key: const Key('player-title'),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0xFFB33430),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              title!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            name,
            key: const Key('player-name'),
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: fontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
        ),
        if (rating != null) ...[
          const SizedBox(width: 6),
          Text(
            '($rating)',
            key: const Key('player-rating'),
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.5,
              color: Palette.textMuted,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ],
    );

    return SizedBox(
      height: height,
      child: Row(
        children: [
          _Avatar(url: avatarUrl),
          const SizedBox(width: Space.md),
          Expanded(
            // The name at the top of the avatar's height and the captured
            // pieces at the bottom, with air between.
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [nameRow, ?captured],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final placeholder = PlayerAvatarPlaceholder(
      key: const Key('avatar-placeholder'),
      width: PlayerCard.avatarWidth,
      height: PlayerCard.avatarHeight,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.sm),
      child: url == null
          ? placeholder
          : Image.network(
              url!,
              key: const Key('avatar-image'),
              width: PlayerCard.avatarWidth,
              height: PlayerCard.avatarHeight,
              cacheHeight: pictureHeight(context, PlayerCard.avatarHeight),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
