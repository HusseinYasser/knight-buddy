import 'package:material_ui/material_ui.dart';

import '../../widgets/section_card.dart';
import '../../data/app_session.dart';
import '../../learning/profile_catch_up.dart';
import '../../theme.dart';
import '../more/connect_button.dart';

class AnalyzeCard extends StatelessWidget {
  const AnalyzeCard({
    super.key,
    required this.session,
    required this.catchUp,
    required this.onAnalyze,
  });

  final AppSession session;
  final ProfileCatchUp? catchUp;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: Palette.textMuted,
    );
    final b = catchUp;
    return SectionCard(
      key: const Key('profile-analyze-card'),
      title: 'Build it from your games',
      child: b == null
          ? _idle(context, muted)
          : ListenableBuilder(
              listenable: b,
              builder: (context, _) => _forRun(context, b, muted),
            ),
    );
  }

  Widget _button({required String label}) => FilledButton.icon(
    key: const Key('profile-analyze'),
    onPressed: onAnalyze,
    style: FilledButton.styleFrom(
      backgroundColor: Brand.green,
      foregroundColor: Brand.onGreen,
    ),
    icon: const Icon(Icons.insights_rounded),
    label: Text(label),
  );

  Widget _idle(BuildContext context, TextStyle? muted) {
    if (session.username == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Connect your chess.com account, and I can analyze your recent '
            'games here.',
            key: const Key('profile-needs-account'),
            style: muted,
          ),
          const SizedBox(height: Space.md),
          const ConnectButton(key: Key('analyze-connect')),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'I will look at your latest games from chess.com on this phone and '
          'add your mistakes to the profile. It takes a few seconds a game.',
          style: muted,
        ),
        const SizedBox(height: Space.md),
        _button(label: 'Analyze more games'),
      ],
    );
  }

  static const _allIn =
      'All your recent games are in your profile. '
      'New ones are added by themselves.';

  /// Older records that were only brought up to date are not new games.
  static String _doneText(ProfileCatchUp b) {
    final added = b.total - b.reanalysing;
    if (added == 0) return _allIn;
    final text = added == 1 ? 'Added 1 game.' : 'Added $added games.';
    return b.moreGames == 0 ? '$text $_allIn' : text;
  }

  Widget _forRun(BuildContext context, ProfileCatchUp b, TextStyle? muted) {
    // Work the user did not ask for is not their concern.
    if (!b.isAsked) {
      final nothingLeft = b.status == CatchUpStatus.done && b.moreGames == 0;
      return nothingLeft && session.username != null
          ? Text(_allIn, key: const Key('profile-all-in'), style: muted)
          : _idle(context, muted);
    }
    switch (b.status) {
      case CatchUpStatus.idle:
        return _idle(context, muted);
      case CatchUpStatus.fetching:
      case CatchUpStatus.running:
        final fetching = b.status == CatchUpStatus.fetching;
        return Column(
          key: const Key('profile-progress'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fetching || b.total == 0 ? null : b.done / b.total,
                minHeight: 8,
                color: Brand.greenBright,
                backgroundColor: Surfaces.page,
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              fetching
                  ? 'Fetching your games from chess.com...'
                  : 'Looking through your games. You can keep using the app.',
              style: muted,
            ),
            const SizedBox(height: Space.sm),
            TextButton(
              key: const Key('profile-cancel'),
              style: TextButton.styleFrom(
                foregroundColor: Brand.greenBright,
                padding: EdgeInsets.zero,
                minimumSize: const Size(64, 44),
                alignment: Alignment.centerLeft,
              ),
              onPressed: b.cancel,
              child: const Text('Cancel'),
            ),
          ],
        );
      case CatchUpStatus.done:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: const Key('profile-done'),
              _doneText(b),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (b.moreGames > 0) ...[
              const SizedBox(height: Space.md),
              _button(label: 'Analyze more games'),
            ],
          ],
        );
      case CatchUpStatus.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: const Key('profile-error'),
              b.error ?? 'Something went wrong.',
              style: muted?.copyWith(color: Palette.loss),
            ),
            const SizedBox(height: Space.md),
            _button(label: 'Try again'),
          ],
        );
      case CatchUpStatus.cancelled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stopped. Games finished so far are kept.', style: muted),
            const SizedBox(height: Space.md),
            _button(label: 'Analyze more games'),
          ],
        );
    }
  }
}
