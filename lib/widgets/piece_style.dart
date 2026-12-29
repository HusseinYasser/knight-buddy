import 'package:chessground/chessground.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The piece set used everywhere: board, move strip and captured pieces.
///
/// Cburnett is the default: the clean, flat set Lichess uses by default too.
final pieceSetNotifier = ValueNotifier<PieceSet>(PieceSet.cburnett);

const _prefKey = 'piece-set';

/// Sets offered in the Options sheet. Only these are in the Android app: see
/// `bundledPieceSets` in android/app/build.gradle.kts.
///
/// Only sets whose licence fits a GPL app belong here. Many sets chessground
/// ships are non-commercial (CC BY-NC-SA) and must not be added. Licences, from
/// Lichess's COPYING.md: Merida (Armando Hernandez Marroquin) and Cburnett
/// (Colin M.L. Burnett) GPLv2+; Celtic and Fantasy (Maurizio Monge) MIT;
/// RhosGFX CC0; mpchess (Maxime Chupin) GPLv3+.
const offeredPieceSets = [
  PieceSet.cburnett,
  PieceSet.merida,
  PieceSet.celtic,
  PieceSet.fantasy,
  PieceSet.rhosgfx,
  PieceSet.mpchess,
];

/// Restores the saved choice. Never throws: a missing store just means the
/// default.
Future<void> loadPieceSet() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_prefKey);
    final match = offeredPieceSets.where((s) => s.name == name);
    if (match.isNotEmpty) pieceSetNotifier.value = match.first;
  } on Object {
    // Keep the default.
  }
}

Future<void> choosePieceSet(PieceSet set) async {
  pieceSetNotifier.value = set;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, set.name);
  } on Object {
    // The choice still applies for this session.
  }
}
