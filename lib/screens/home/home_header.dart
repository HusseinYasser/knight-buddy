import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/player_avatar.dart';
import 'home_controller.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.username,
    required this.profile,
    required this.onAvatarTap,
  });

  final String? username;
  final HomeController profile;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('home-header'),
    padding: EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.sm),
    child: Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AppLogo(size: 36),
          ),
        ),
        ListenableBuilder(
          listenable: profile,
          builder: (context, _) => _AvatarChip(
            username: username,
            avatarUrl: profile.profile.value?.avatarUrl,
            onTap: onAvatarTap,
          ),
        ),
      ],
    ),
  );
}

class _AvatarChip extends StatelessWidget {
  const _AvatarChip({
    required this.username,
    required this.avatarUrl,
    required this.onTap,
  });

  final String? username;
  final String? avatarUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const fallback = PlayerAvatarPlaceholder(width: 36, height: 36);
    return Semantics(
      button: true,
      label: 'Account',
      child: InkResponse(
        key: const Key('home-avatar'),
        onTap: onTap,
        radius: 28,
        child: Padding(
          padding: const EdgeInsets.all(Space.sm),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.sm),
            child: avatarUrl == null
                ? fallback
                : Image.network(
                    avatarUrl!,
                    width: 36,
                    height: 36,
                    cacheHeight: pictureHeight(context, 36),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}
