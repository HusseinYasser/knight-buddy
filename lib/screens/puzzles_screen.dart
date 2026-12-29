import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../learning/mistake_tag.dart';
import '../puzzles/puzzle.dart';
import '../puzzles/puzzle_progress_store.dart';
import '../puzzles/puzzle_queue.dart';
import '../puzzles/own_puzzle_builder.dart';
import '../theme.dart';
import '../widgets/coach_avatar.dart';
import '../widgets/motion.dart';
import '../widgets/puzzle_thumb.dart';
import '../widgets/skeleton.dart';
import 'profile_screen.dart';
import 'puzzle_library_section.dart';
import 'puzzle_solver_screen.dart';
import '../look.dart';
import '../widgets/look_card.dart';

/// Opens the trainer on [puzzles].
Future<void> openPuzzleSolver(
  BuildContext context,
  List<Puzzle> puzzles, {
  String title = 'Your mistakes',
}) {
  if (puzzles.isEmpty) return Future.value();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PuzzleSolverScreen(puzzles: puzzles, title: title),
    ),
  );
}

/// How many puzzles a training session has.
const sessionSize = 10;

/// The Puzzles tab: puzzles made from the user's own mistakes, what is due,
/// and how the training is going.
class PuzzlesScreen extends StatelessWidget {
  const PuzzlesScreen({super.key, this.now});

  /// The time "now" for what is due. Tests pass a fixed one.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([session.profile, session.puzzles]),
        builder: (context, _) {
          if (!session.profile.loaded || !session.puzzles.loaded) {
            return const _Loading();
          }
          return _Content(session: session, now: now ?? DateTime.now());
        },
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.session, required this.now});

  final AppSession session;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final games = session.profile.games;
    final puzzles = ownPuzzles(games);
    final progress = session.puzzles;
    final counts = countQueue(puzzles, progress.all, now: now);
    final stats = games.isEmpty ? null : ProfileStats.compute(games);
    final weak = stats == null
        ? const <MistakeTag>[]
        : [
            for (final t in stats.tags)
              if (t.tag != MistakeTag.other) t.tag,
          ];

    void train() {
      final queue = nextDue(
        puzzles,
        progress.all,
        weakTags: weak,
        now: now,
        limit: sessionSize,
      );
      final list = queue.isEmpty
          ? practiceAgain(puzzles, progress.all, limit: sessionSize)
          : queue;
      openPuzzleSolver(context, list);
    }

    final children = <Widget>[
      Text('Puzzles', style: Theme.of(context).textTheme.headlineSmall),
      if (puzzles.isEmpty)
        _EmptyCard(hasGames: games.isNotEmpty)
      else
        _TrainCard(total: puzzles.length, counts: counts, onTrain: train),
      _StatsRow(progress: progress, now: now),
      LibrarySections(stats: stats, now: now),
      if (puzzles.isNotEmpty)
        _PuzzleList(puzzles: puzzles, progress: progress, now: now),
    ];
    return ListView.separated(
      key: const Key('puzzles-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.md,
        Space.lg,
        Space.xl,
      ),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(height: Space.lg),
      itemBuilder: (_, i) => FadeSlideIn(index: i, child: children[i]),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Padding(
    key: Key('puzzles-loading'),
    padding: EdgeInsets.all(Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Skeleton(width: 120, height: 24),
        SizedBox(height: Space.lg),
        Skeleton(height: 150, radius: Radii.card),
        SizedBox(height: Space.lg),
        Skeleton(height: 72, radius: Radii.card),
      ],
    ),
  );
}

/// The green card with the coach, how many puzzles there are, and the button.
class _TrainCard extends StatelessWidget {
  const _TrainCard({
    required this.total,
    required this.counts,
    required this.onTrain,
  });

  final int total;
  final QueueCounts counts;
  final VoidCallback onTrain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final waiting = counts.total;
    final status = waiting == 0
        ? 'All caught up. You can practice them again whenever you like.'
        : [
            if (counts.due > 0) '${counts.due} due again',
            if (counts.fresh > 0) '${counts.fresh} new',
          ].join(' · ');
    final label = waiting == 0
        ? 'Practice again'
        : 'Train now (${waiting < sessionSize ? waiting : sessionSize})';
    return Container(
      key: const Key('puzzles-train-card'),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.card + 4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Brand.green, Brand.greenDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Train on your mistakes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      '$total ${total == 1 ? 'puzzle' : 'puzzles'} from your '
                      'own games',
                      key: const Key('puzzles-total'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: look.onAccent.withValues(alpha: 0.88),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status,
                      key: const Key('puzzles-status'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: look.onAccent.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              const CoachAvatar(size: 84, mood: CoachMood.thinking),
            ],
          ),
          const SizedBox(height: Space.lg),
          PressScale(
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                key: const Key('puzzles-train'),
                onPressed: onTrain,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Brand.greenDeep,
                  shape: look.buttonShape,
                  textStyle: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: Type.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                icon: const Icon(Icons.extension_rounded),
                label: Text(label),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.progress, required this.now});

  final PuzzleProgressStore progress;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final streak = progress.dayStreak(now);
    return Row(
      key: const Key('puzzles-stats'),
      children: [
        Expanded(
          child: _Stat(
            key: const Key('stat-solved'),
            value: '${progress.totalSolved}',
            label: 'Solved',
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: _Stat(
            key: const Key('stat-today'),
            value: '${progress.solvedToday(now)}',
            label: 'Today',
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: _Stat(
            key: const Key('stat-streak'),
            value: '$streak',
            label: streak == 1 ? 'Day streak' : 'Day streak',
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: tabularFigures,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _PuzzleList extends StatelessWidget {
  const _PuzzleList({
    required this.puzzles,
    required this.progress,
    required this.now,
  });

  final List<Puzzle> puzzles;
  final PuzzleProgressStore progress;
  final DateTime now;

  static const shown = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = puzzles.take(shown).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FROM YOUR GAMES',
          style: theme.textTheme.labelSmall?.copyWith(
            color: Palette.textMuted,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.md),
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          _PuzzleRow(
            puzzle: list[i],
            state: progress.progressOf(list[i].id),
            now: now,
            onTap: () => openPuzzleSolver(context, [list[i]]),
          ),
        ],
        if (puzzles.length > shown)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Text(
              '${puzzles.length - shown} older puzzles are in your training.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Palette.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}

class _PuzzleRow extends StatelessWidget {
  const _PuzzleRow({
    required this.puzzle,
    required this.state,
    required this.now,
    required this.onTap,
  });

  final Puzzle puzzle;
  final PuzzleProgress state;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = puzzle.tags.isEmpty ? null : puzzle.tags.first;
    final ply = puzzle.ply;
    final opponent = puzzle.opponent;
    final detail = [
      if (opponent != null) 'vs $opponent',
      if (ply != null) 'move ${(ply + 1) ~/ 2}',
    ].join(' · ');
    return LookCard(
      key: Key('puzzle-row-${puzzle.id}'),
      color: theme.colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(Radii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.sm + 2),
          child: Row(
            children: [
              PuzzleThumb(puzzle: puzzle, size: 56),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag?.label ?? 'From your game',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Palette.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              _StatusChip(state: state, now: now),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.state, required this.now});

  final PuzzleProgress state;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color color;
    if (state.isNew) {
      text = 'New';
      color = Palette.win;
    } else if (state.isDue(now)) {
      text = 'Due';
      color = const Color(0xFFE0A93B);
    } else {
      text = state.solved ? 'Solved' : 'Later';
      color = Palette.textMuted;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: Type.caption,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.hasGames});

  /// Games have been analysed, but none of their mistakes made a good puzzle.
  final bool hasGames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('puzzles-empty'),
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Column(
        children: [
          const CoachAvatar(size: 88, mood: CoachMood.thinking),
          const SizedBox(height: Space.md),
          Text(
            hasGames ? 'No puzzles yet' : 'Puzzles from your own mistakes',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            hasGames
                ? 'The games you analyzed had no mistake big enough to make a '
                      'good puzzle. Analyze more games and they will show up '
                      'here.'
                : 'Analyze a few of your games. Every serious mistake becomes '
                      'a puzzle here, so you can find what you missed.',
            key: const Key('puzzles-blurb'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Palette.textMuted,
            ),
          ),
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              key: const Key('puzzles-analyze'),
              onPressed: () => openProfile(context),
              style: FilledButton.styleFrom(
                backgroundColor: Brand.green,
                foregroundColor: Brand.onGreen,
                shape: look.buttonShape,
                textStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: Type.title,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.insights_rounded),
              label: const Text('Analyze your games'),
            ),
          ),
        ],
      ),
    );
  }
}
