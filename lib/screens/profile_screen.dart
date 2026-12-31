import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../theme.dart';
import '../widgets/catch_up_scope.dart';
import '../widgets/motion.dart';
import 'profile/owner_card.dart';
import 'profile/profile_states.dart';
import 'profile/summary_card.dart';
import 'profile/weak_spots_section.dart';
import 'profile/phase_card.dart';
import 'profile/trend_card.dart';
import 'profile/analyze_card.dart';

/// Opens the profile screen.
Future<void> openProfile(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen()));

/// What the user keeps getting wrong, counted from their own analysed games:
/// the patterns behind their mistakes, the phase of the game, and the trend.
/// Everything here is plain counting; nothing is sent anywhere.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// Starts (or restarts) the catch-up over the recent chess.com games. It is
  /// the same background job the app runs when it opens, so there is only
  /// ever one; it keeps going if the screen is left.
  void _analyze() => CatchUpScope.maybeOf(context)?.start(asked: true);

  Future<void> _reset(AppSession session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset this profile?'),
        content: Text(
          'This forgets every mistake counted for '
          '${session.username ?? 'this profile'}. Your games, your puzzle '
          'progress and your chess.com account are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('profile-reset-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // A background run would add the games it is on to the empty profile.
    CatchUpScope.maybeOf(context)?.profileReset();
    await session.profile.clear();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final store = session.profile;
    return Scaffold(
      key: const Key('profile-screen'),
      appBar: AppBar(title: const Text('Your profile')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (!store.loaded) return const ProfileSkeleton();
            final stats = ProfileStats.compute(store.games);
            final children = <Widget>[
              OwnerCard(username: session.username),
              if (stats.isEmpty)
                const EmptyProfileCard()
              else ...[
                SummaryCard(stats: stats),
                WeakSpotsSection(stats: stats),
                if (stats.seriousMoves > 0) PhaseCard(stats: stats),
                TrendCard(stats: stats, all: store.games),
              ],
              AnalyzeCard(
                session: session,
                catchUp: CatchUpScope.maybeOf(context),
                onAnalyze: _analyze,
              ),
              if (!stats.isEmpty)
                Align(
                  child: TextButton(
                    key: const Key('profile-reset'),
                    style: TextButton.styleFrom(
                      foregroundColor: Palette.textMuted,
                    ),
                    onPressed: () => _reset(session),
                    child: const Text('Reset profile'),
                  ),
                ),
            ];
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.xl,
              ),
              itemCount: children.length,
              separatorBuilder: (_, _) => const SizedBox(height: Space.md),
              itemBuilder: (_, i) => FadeSlideIn(index: i, child: children[i]),
            );
          },
        ),
      ),
    );
  }
}
