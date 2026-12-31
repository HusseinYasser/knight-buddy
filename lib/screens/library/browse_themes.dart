import 'package:material_ui/material_ui.dart';

import '../../data/app_session.dart';
import '../../puzzles/library_level.dart';
import '../../puzzles/puzzle_theme.dart';
import '../../theme.dart';
import '../../look.dart';
import '../../widgets/look_card.dart';
import 'start_library_session.dart';
import 'library_progress.dart';
import 'theme_badge.dart';
import 'library_label.dart';

class BrowseThemes extends StatelessWidget {
  const BrowseThemes({
    super.key,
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
        const LibraryLabel('Browse by theme'),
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
    final progress = progressOn(session, [theme.name], band: band);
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
              ThemeBadge(name: theme.name, size: 38),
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
                      countLine(progress),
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
