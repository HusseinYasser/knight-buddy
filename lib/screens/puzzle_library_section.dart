import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../learning/profile_stats.dart';
import '../puzzles/puzzle_library.dart';
import '../puzzles/puzzle_theme.dart';
import '../theme.dart';
import 'library/recommended_themes.dart';
import 'library/browse_themes.dart';
import 'library/library_states.dart';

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
            return const LibraryLoading();
          case LibraryStatus.failed:
            return LibraryError(
              message: library.error ?? 'The puzzles could not load.',
              onRetry: library.retry,
            );
          case LibraryStatus.ready:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RecommendedThemes(
                  session: session,
                  recommendations: recommendThemes(
                    widget.stats?.tags ?? const [],
                  ),
                  now: widget.now,
                ),
                const SizedBox(height: Space.xl),
                BrowseThemes(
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
