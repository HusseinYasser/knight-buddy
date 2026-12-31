import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../analysis/move_review.dart' show MoveMark;
import '../../play/coach_game_controller.dart';
import '../../play/coach_level.dart';
import '../../widgets/coach_avatar.dart';
import '../../widgets/coach_says.dart';

/// What the coach says during a game: about the last move, or whose turn it is,
/// or how the game ended. While looking back, about the move on the board.
class PlayCoachSays extends StatelessWidget {
  const PlayCoachSays({
    super.key,
    required this.game,
    required this.shown,
    required this.user,
    required this.level,
    required this.newLevel,
    required this.height,
  });

  final CoachGameController game;

  /// How many moves are on the board while looking back, or null.
  final int? shown;
  final Side user;
  final CoachLevel level;

  /// The coach's level after the game, once it is over.
  final CoachLevel? newLevel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final n = shown;
    final live = n == null;
    // The result has the last word, but looking back still tells the rest.
    final remark = live ? (game.isOver ? null : game.remark) : game.remarkAt(n);
    return CoachSays(
      boxHeight: height,
      maxLines: 5,
      title: remark?.title,
      text:
          remark?.text ??
          (live ? _statusLine() : 'Nothing to add about this move.'),
      mover: user,
      mood: live && game.isOver
          ? (game.result == CoachResult.win
                ? CoachMood.celebrating
                : CoachMood.normal)
          : switch (remark?.mark) {
              MoveMark.brilliant ||
              MoveMark.great ||
              MoveMark.best => CoachMood.celebrating,
              MoveMark.inaccuracy => CoachMood.thinking,
              MoveMark.mistake ||
              MoveMark.miss ||
              MoveMark.blunder => CoachMood.worried,
              _ => CoachMood.normal,
            },
    );
  }

  String _statusLine() => switch (game.status) {
    CoachGameStatus.yourMove => 'Your move.',
    CoachGameStatus.coachThinking => 'Let me think...',
    CoachGameStatus.engineFailed => 'The chess engine stopped working.',
    CoachGameStatus.over => '${game.ending}${_levelText()}',
  };

  String _levelText() {
    final next = newLevel;
    if (next == null || next == level) return '';
    return ' Coach level now ${next.value}';
  }
}
