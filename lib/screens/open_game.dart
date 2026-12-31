import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_session.dart';
import '../models/chesscom_profile.dart';
import '../models/parsed_game.dart';
import 'game_viewer.dart';

/// Opens [game] in the viewer and remembers it as the last game, so Home can
/// offer to continue it. [pgn] is the text the game was parsed from.
/// [fromChessCom]: it was fetched from chess.com, so it may count in the
/// profile.
Future<void> openGameViewer(
  BuildContext context, {
  required ParsedGame game,
  required String pgn,
  Side orientation = Side.white,
  int initialIndex = 0,
  bool fromChessCom = false,
  Future<ChessComProfile> Function(String username)? profileLoader,
}) {
  final session = SessionScope.maybeOf(context);
  session?.recordGame(
    SavedGame.of(
      game,
      pgn: pgn,
      orientation: orientation,
      online: fromChessCom,
      index: initialIndex,
    ),
  );
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GameViewer(
        game: game,
        initialOrientation: orientation,
        initialIndex: initialIndex,
        profileLoader: profileLoader,
        fromChessCom: fromChessCom,
        onMoved: session?.rememberPlace,
      ),
    ),
  );
}
