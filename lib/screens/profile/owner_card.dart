import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../theme.dart';

/// Whose profile this is: the connected chess.com account (each account has
/// its own), or a note that none is connected.
class OwnerCard extends StatelessWidget {
  const OwnerCard({super.key, required this.username});

  final String? username;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = username;
    return SectionCard(
      key: const Key('profile-owner'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            user == null ? 'No account connected' : 'Profile: $user',
            key: const Key('profile-owner-name'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            user == null
                ? 'Connect your chess.com account in More to build a '
                      'profile from your own games.'
                : 'Counted from your own games only.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
