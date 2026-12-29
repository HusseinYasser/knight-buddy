import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../analysis/move_review.dart';
import '../theme.dart';

/// How the coach looks. One face per mood, picked from the verdict.
enum CoachMood {
  normal('calm'),
  thinking('thinking'),
  worried('worried'),
  celebrating('celebrating');

  const CoachMood(this.label);

  /// Used for the accessibility label.
  final String label;
}

/// The coach's face for a move.
///
/// * brilliant, great or best move (this includes finding a forced mate): celebrating
/// * mistake, blunder, or a missed chance: worried
/// * inaccuracy: thinking
/// * excellent, good or quiet moves, the opponent's moves, no verdict yet (or the engine
///   is still working): normal
CoachMood coachMoodFor(
  MoveQuality? quality, {
  bool isMiss = false,
  bool isSpecial = false,
  bool yourMove = true,
}) {
  if (quality == null || !yourMove) return CoachMood.normal;
  if (isMiss) return CoachMood.worried;
  if (isSpecial) return CoachMood.celebrating;
  return switch (quality) {
    MoveQuality.best => CoachMood.celebrating,
    MoveQuality.inaccuracy => CoachMood.thinking,
    MoveQuality.mistake || MoveQuality.blunder => CoachMood.worried,
    MoveQuality.excellent ||
    MoveQuality.good ||
    MoveQuality.book => CoachMood.normal,
  };
}

/// The coach's face in a round badge on a green background.
class CoachAvatar extends StatelessWidget {
  const CoachAvatar({super.key, this.mood = CoachMood.normal, this.size = 44});

  final CoachMood mood;
  final double size;

  static String assetFor(CoachMood mood) =>
      'assets/coach/coach_${mood.name}.png';

  /// Loads all four faces into the image cache so the face never flickers
  /// when it changes. Safe to call more than once.
  static void precache(BuildContext context) {
    for (final mood in CoachMood.values) {
      unawaited(
        precacheImage(
          AssetImage(assetFor(mood)),
          context,
        ).then<void>((_) {}, onError: (Object _) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Coach, ${mood.label}',
      image: true,
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Brand.green, Brand.greenDeep],
            ),
            border: Border.all(
              color: Brand.greenBright.withValues(alpha: 0.55),
              width: 1.5,
            ),
          ),
          child: ClipOval(
            child: AnimatedSwitcher(
              duration: animate
                  ? const Duration(milliseconds: 180)
                  : Duration.zero,
              child: Image.asset(
                assetFor(mood),
                key: ValueKey(mood),
                width: size,
                height: size,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The coach as a free-standing figure with no badge: head and shoulders,
/// filling whatever box it gets.
class CoachFigure extends StatelessWidget {
  const CoachFigure({super.key, this.mood = CoachMood.normal, this.size = 58});

  final CoachMood mood;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Coach, ${mood.label}',
    image: true,
    child: ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: Image.asset(
            CoachAvatar.assetFor(mood),
            key: ValueKey(mood),
            width: size,
            height: size,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
      ),
    ),
  );
}
