import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../puzzles/library_level.dart';
import '../puzzles/puzzle.dart';
import '../puzzles/puzzle_library.dart';
import '../puzzles/puzzle_rounds.dart';
import '../puzzles/puzzle_theme.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/skeleton.dart';
import 'puzzle_solver_screen.dart';
import '../look.dart';
import '../widgets/look_card.dart';

/// How many puzzles one library session has.
const librarySessionSize = 10;

/// A small picture for a theme, from the built-in icons.
IconData themeIcon(String name) => switch (name) {
  'hangingPiece' => Icons.pan_tool_alt_outlined,
  'fork' => Icons.call_split_rounded,
  'pin' => Icons.push_pin_outlined,
  'skewer' => Icons.straighten_rounded,
  'discoveredAttack' => Icons.visibility_outlined,
  'deflection' => Icons.alt_route_rounded,
  'attraction' => Icons.my_location_rounded,
  'sacrifice' => Icons.local_fire_department_outlined,
  'trappedPiece' => Icons.lock_outline_rounded,
  'capturingDefender' => Icons.shield_outlined,
  'exposedKing' => Icons.crisis_alert_rounded,
  'quietMove' => Icons.volume_off_outlined,
  'defensiveMove' => Icons.security_rounded,
  'promotion' => Icons.north_rounded,
  'advantage' => Icons.trending_up_rounded,
  'mateIn1' => Icons.looks_one_outlined,
  'mateIn2' => Icons.looks_two_outlined,
  'mateIn3' => Icons.looks_3_outlined,
  'backRankMate' => Icons.view_agenda_outlined,
  'smotheredMate' => Icons.inventory_2_outlined,
  'opening' => Icons.play_circle_outline_rounded,
  'endgame' => Icons.flag_outlined,
  'pawnEndgame' => Icons.arrow_upward_rounded,
  'rookEndgame' => Icons.castle_outlined,
  _ => Icons.extension_outlined,
};

/// Starts a library session on [themes] (any when empty).
///
/// With no [band] the puzzles follow the player's level: they start at the
/// player's rating and get harder or easier as the puzzles go (see
/// [LibraryLevel]), the next one being chosen after each. With a [band] the
/// puzzles stay inside it.
Future<void> startLibrarySession(
  BuildContext context, {
  required Set<String> themes,
  required String title,
  Difficulty? band,
  DateTime? now,
}) {
  final session = SessionScope.of(context);
  final library = session.library;
  final store = session.puzzles;
  final initial = session.rapidRating ?? LibraryLevel.defaultStart;
  final at = now ?? DateTime.now();

  int target() => band?.target ?? store.levelFor(initial).target;
  List<Puzzle> pick(int limit, Set<String> skip) => pickLibrary(
    library.puzzles,
    store.all,
    themes: themes,
    target: target(),
    band: band,
    now: at,
    limit: limit,
    skip: skip,
  );

  var list = pick(librarySessionSize, const {});
  if (list.isEmpty) {
    list = practiceLibraryAgain(
      library.puzzles,
      store.all,
      themes: themes,
      band: band,
      limit: librarySessionSize,
    );
  }
  if (list.isEmpty) return Future.value();
  // Only "For me" follows the player's level puzzle by puzzle; every mode goes
  // on round after round until the theme (or the band) is used up.
  final follows = band == null;
  final rounds = PuzzleRounds(
    size: librarySessionSize,
    next: (seen, limit) => pick(limit, seen),
    again: (seen, limit) => practiceLibraryAgain(
      library.puzzles,
      store.all,
      themes: themes,
      band: band,
      limit: limit,
      skip: seen,
    ),
    progress: () => themeCount(library.puzzles, store.all, themes, band: band),
    exhaustedText: band == null
        ? "You've done every $title puzzle for now."
        : "You've done every $title puzzle at this level.",
  );
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PuzzleSolverScreen(
        puzzles: list,
        title: title,
        rounds: rounds,
        pickNext: follows ? (used) => pick(1, used).firstOrNull : null,
        onResult: follows
            ? (clean) => unawaited(
                store.applyLevelResult(clean: clean, initial: initial),
              )
            : null,
      ),
    ),
  );
}

/// How many puzzles the next round of [themes] would have (0 to a full
/// round), for the label on a Start button.
int _roundPreview(
  AppSession session,
  Set<String> themes,
  Difficulty? band,
  DateTime now,
) {
  final initial = session.rapidRating ?? LibraryLevel.defaultStart;
  final target = band?.target ?? session.puzzles.levelFor(initial).target;
  return pickLibrary(
    session.library.puzzles,
    session.puzzles.all,
    themes: themes,
    target: target,
    band: band,
    now: now,
    limit: librarySessionSize,
  ).length;
}

/// "313 puzzles" or "313 puzzles · 24 solved": always a count of puzzles.
String _countLine(({int total, int solved}) c) => c.solved == 0
    ? '${c.total} puzzles'
    : '${c.total} puzzles · ${c.solved} solved';

/// The two library sections of the Puzzles tab: "Recommended for you" and
/// "Browse by theme". Reads the pack the first time it is built.
class LibrarySections extends StatefulWidget {
  const LibrarySections({super.key, required this.stats, this.now});

  /// What the user keeps getting wrong, or null when no game is analysed.
  final ProfileStats? stats;
  final DateTime? now;

  @override
  State<LibrarySections> createState() => _LibrarySectionsState();
}

class _LibrarySectionsState extends State<LibrarySections> {
  /// null = "For me": the level follows the player.
  Difficulty? _band;
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final library = SessionScope.of(context).library;
    // After this frame: loading tells the listeners, which must not happen
    // while the tree is being built.
    scheduleMicrotask(library.load);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([session.library, session.puzzles]),
      builder: (context, _) {
        final library = session.library;
        switch (library.status) {
          case LibraryStatus.idle:
          case LibraryStatus.loading:
            return const _LibraryLoading();
          case LibraryStatus.failed:
            return _LibraryError(
              message: library.error ?? 'The puzzles could not load.',
              onRetry: library.retry,
            );
          case LibraryStatus.ready:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Recommended(
                  session: session,
                  recommendations: recommendThemes(
                    widget.stats?.tags ?? const [],
                  ),
                  now: widget.now,
                ),
                const SizedBox(height: Space.xl),
                _Browse(
                  session: session,
                  band: _band,
                  onBand: (b) => setState(() => _band = b),
                  now: widget.now,
                ),
              ],
            );
        }
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Palette.textMuted,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// How many puzzles of [themes] exist (inside [band]) and are solved.
({int total, int solved}) _progressOn(
  AppSession session,
  Iterable<String> themes, {
  Difficulty? band,
}) => themeCount(
  session.library.puzzles,
  session.puzzles.all,
  themes,
  band: band,
);

class _Recommended extends StatelessWidget {
  const _Recommended({
    required this.session,
    required this.recommendations,
    required this.now,
  });

  final AppSession session;
  final List<ThemeRecommendation> recommendations;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final fromProfile = recommendations.any((r) => r.tag != null);
    return Column(
      key: const Key('library-recommended'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Recommended for you'),
        const SizedBox(height: Space.xs),
        Text(
          fromProfile
              ? 'Practice for the slips that show up most in your games.'
              : 'Good places to start. Analyze some of your games and '
                    'these will follow your own slips.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Palette.textMuted),
        ),
        const SizedBox(height: Space.md),
        for (var i = 0; i < recommendations.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.sm),
          _RecommendationCard(
            recommendation: recommendations[i],
            progress: _progressOn(session, recommendations[i].themes),
            startLabel: _startLabel(
              _progressOn(session, recommendations[i].themes),
              _roundPreview(
                session,
                recommendations[i].themes.toSet(),
                null,
                now ?? DateTime.now(),
              ),
            ),
            onStart: () => startLibrarySession(
              context,
              themes: recommendations[i].themes.toSet(),
              title: recommendations[i].title,
              now: now,
            ),
          ),
        ],
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.recommendation,
    required this.progress,
    required this.startLabel,
    required this.onStart,
  });

  final ThemeRecommendation recommendation;
  final ({int solved, int total}) progress;

  /// "Start 10", "Continue" or "Practise".
  final String startLabel;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tag = recommendation.tag;
    final n = recommendation.count;
    final times = n == 1 ? 'once' : '$n times';
    // Say the slip by its own name only when that adds something.
    final sameName =
        tag?.label.toLowerCase() == recommendation.title.toLowerCase();
    final why = tag == null
        ? 'A good place to start'
        : sameName
        ? 'Came up $times in your games'
        : '${tag.label}: $times in your games';
    final blurb = PuzzleThemes.byName(recommendation.themes.first)?.blurb;
    return Container(
      key: Key('recommended-${recommendation.key}'),
      padding: const EdgeInsets.all(Space.md),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainer,
        shape: look.cardShape,
      ),
      child: Row(
        children: [
          _ThemeBadge(name: recommendation.key, size: 48),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recommendation.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tag == null ? Palette.textMuted : Palette.text,
                  ),
                ),
                if (tag == null && blurb != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    blurb,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Palette.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  _countLine(progress),
                  key: Key('recommended-solved-${recommendation.key}'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          PressScale(
            child: FilledButton(
              key: Key('recommended-start-${recommendation.key}'),
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: Brand.green,
                foregroundColor: Brand.onGreen,
                minimumSize: const Size(68, 44),
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                shape: look.buttonShape,
                textStyle: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(startLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a Start button says: the round it starts, "Continue" when the theme
/// is under way, or "Practise" when everything new is done.
String _startLabel(({int total, int solved}) progress, int roundSize) {
  if (roundSize == 0) return 'Practice';
  return progress.solved > 0 ? 'Continue' : 'Start $roundSize';
}

/// A round green badge with the theme's icon.
class _ThemeBadge extends StatelessWidget {
  const _ThemeBadge({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Brand.green.withValues(alpha: 0.22),
    ),
    child: Icon(themeIcon(name), size: size * 0.5, color: Brand.greenLight),
  );
}

class _Browse extends StatelessWidget {
  const _Browse({
    required this.session,
    required this.band,
    required this.onBand,
    required this.now,
  });

  final AppSession session;
  final Difficulty? band;
  final ValueChanged<Difficulty?> onBand;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = session.rapidRating ?? LibraryLevel.defaultStart;
    final level = session.puzzles.levelFor(initial).target;
    final hint = band == null
        ? 'Puzzles around your level (about $level on Lichess). They get '
              'harder as you solve them.'
        : 'Puzzles rated ${band!.min} to ${band!.max} on Lichess, where ratings '
              'run higher than on chess.com.';
    return Column(
      key: const Key('library-browse'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionLabel('Browse by theme'),
        const SizedBox(height: Space.md),
        Row(
          key: const Key('library-bands'),
          children: [
            _BandChip(
              key: const Key('band-me'),
              label: 'For me',
              selected: band == null,
              onTap: () => onBand(null),
            ),
            for (final b in Difficulty.values) ...[
              const SizedBox(width: Space.sm),
              _BandChip(
                key: Key('band-${b.name}'),
                label: b.label,
                selected: band == b,
                onTap: () => onBand(b),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.sm),
        Text(
          hint,
          key: const Key('library-band-hint'),
          style: theme.textTheme.bodySmall?.copyWith(color: Palette.textMuted),
        ),
        for (final group in ThemeGroup.values) ...[
          const SizedBox(height: Space.lg),
          Text(
            group.label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.sm),
          _ThemeGrid(
            themes: PuzzleThemes.inGroup(group),
            session: session,
            band: band,
            onTap: (t) => startLibrarySession(
              context,
              themes: {t.name},
              title: t.label,
              band: band,
              now: now,
            ),
          ),
        ],
      ],
    );
  }
}

class _BandChip extends StatelessWidget {
  const _BandChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? Brand.green : look.card,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            height: 38,
            alignment: Alignment.center,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: selected ? Brand.onGreen : Palette.text,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ThemeGrid extends StatelessWidget {
  const _ThemeGrid({
    required this.themes,
    required this.session,
    required this.band,
    required this.onTap,
  });

  final List<PuzzleTheme> themes;
  final AppSession session;
  final Difficulty? band;
  final ValueChanged<PuzzleTheme> onTap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < themes.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: Space.sm));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ThemeTile(
                  theme: themes[i],
                  session: session,
                  band: band,
                  onTap: onTap,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: i + 1 < themes.length
                    ? _ThemeTile(
                        theme: themes[i + 1],
                        session: session,
                        band: band,
                        onTap: onTap,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.theme,
    required this.session,
    required this.band,
    required this.onTap,
  });

  final PuzzleTheme theme;
  final AppSession session;
  final Difficulty? band;
  final ValueChanged<PuzzleTheme> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final progress = _progressOn(session, [theme.name], band: band);
    return LookCard(
      key: Key('theme-${theme.name}'),
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(Radii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onTap(theme),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Row(
            children: [
              _ThemeBadge(name: theme.name, size: 38),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      theme.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _countLine(progress),
                      key: Key('theme-count-${theme.name}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall?.copyWith(
                        color: Palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryLoading extends StatelessWidget {
  const _LibraryLoading();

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

class _LibraryError extends StatelessWidget {
  const _LibraryError({required this.message, required this.onRetry});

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
