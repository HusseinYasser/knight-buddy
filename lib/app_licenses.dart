import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

/// Where the app's source code is (the GPL asks to say so).
const sourceCodeUrl = 'https://github.com/HusseinYasser/knight-buddy';

/// Has to stay in every version that is shared: see TRADEMARKS.md.
const authorCredit =
    'Knight Buddy was originally created by Hussein Yasser, $sourceCodeUrl';

const appLicenseNotice =
    'Knight Buddy is free software. You may use, change and share it under '
    'the GNU General Public License, version 3. It comes with no warranty.';

/// The licence texts Flutter does not collect by itself: ours, and those of
/// the pictures, fonts and data in the app. Details: THIRD_PARTY.md.
///
/// Each entry has a name, our own note about it, and the file with the full
/// licence text (if the licence has to come along).
const _entries = <(String, String, String?)>[
  (
    'Knight Buddy',
    'Copyright (C) 2026 Hussein Yasser and the Knight Buddy contributors\n\n'
        '$authorCredit\n\n'
        '$appLicenseNotice\n\n'
        'Additional terms (section 7 of the license): changed versions must '
        'say that they are changed, and every version must keep the line '
        'above about who created it. No rights are given to use the name '
        '"Knight Buddy", its logo or its icon for them, or the names of the '
        'authors for advertising. See TRADEMARKS.md in the source code.\n\n'
        'Source code: $sourceCodeUrl',
    'LICENSE',
  ),
  (
    'Accuracy calculation (Lichess)',
    'Copyright (C) the Lichess authors and Hussein Yasser\n\n'
        'How the accuracy of a game is worked out follows the code of the '
        'Lichess server (AccuracyPercent.scala in '
        'https://github.com/lichess-org/lila), changed by us: opening moves '
        'are left out, and imperfect moves get no extra point. That one file, '
        'lib/learning/accuracy.dart, is under the GNU Affero General Public '
        'License, version 3 or later.\n\n'
        'Source code: $sourceCodeUrl',
    'assets/licenses/AGPL-3.0.txt',
  ),
  (
    'Stockfish (chess engine)',
    'Copyright (C) 2004-2026 The Stockfish developers\n\n'
        'Stockfish 18, https://stockfishchess.org, under the GNU General '
        'Public License, version 3 or later. The full text is under "Knight '
        'Buddy". It is built into the app through the "stockfish" package by '
        'Arjan Aswal, whose build files we changed.\n\n'
        'Its neural networks are released under CC0 1.0. They were trained on '
        'data from the Leela Chess Zero project (Open Database License).',
    null,
  ),
  (
    'Chess pieces: Cburnett, Merida, mpchess, RhosGFX',
    'Cburnett: Colin M.L. Burnett, GNU GPL version 2 or later.\n\n'
        'Merida: Armando Hernandez Marroquin, GNU GPL version 2 or later.\n\n'
        'mpchess: Maxime Chupin, GNU GPL version 3 or later.\n\n'
        'RhosGFX: RhosGFX, CC0 1.0.\n\n'
        'The text of the GPL, version 3, is under "Knight Buddy".',
    null,
  ),
  (
    'Chess pieces: Celtic, Fantasy',
    'By Maurizio Monge, https://github.com/maurimo/chess-art',
    'assets/licenses/chess-art-MIT.txt',
  ),
  ('Nunito (font)', '', 'assets/fonts/Nunito-OFL.txt'),
  (
    'Comic Letters (font)',
    'This is Bangers, changed by us: without its digits and percent sign, and '
        'with a new name.',
    'assets/fonts/ComicLetters-OFL.txt',
  ),
  (
    'Comic Digits (font)',
    'Copyright (c) 2010 by Brian J. Bonislawsky DBA Astigmatic (AOETI)\n\n'
        'This is Luckiest Guy, changed by us: only its digits and percent '
        'sign, and with a new name.',
    'assets/fonts/ComicDigits-LICENSE.txt',
  ),
  (
    'Material Icons (font)',
    'Copyright 2019 Google LLC. All Rights Reserved. Only the icons the app '
        'uses are included.',
    'assets/licenses/MaterialIcons-LICENSE.txt',
  ),
  (
    'AndroidX, Kotlin and kotlinx.coroutines (Android app)',
    'By The Android Open Source Project, and by JetBrains and the Kotlin '
        'contributors.',
    // The plain Apache License 2.0, as it came with the font.
    'assets/fonts/ComicDigits-LICENSE.txt',
  ),
  (
    'Pictures and data under CC0',
    'The coach: "Open Peeps" by Pablo Stanley, put together with DiceBear.\n\n'
        'Puzzles: the Lichess puzzle database.\n\n'
        'Opening moves: the Lichess openings dataset.\n\n'
        'All released under CC0 1.0: '
        'https://creativecommons.org/publicdomain/zero/1.0/',
    null,
  ),
];

Stream<LicenseEntry> appLicenses() async* {
  for (final (name, note, file) in _entries) {
    final text = file == null ? '' : await rootBundle.loadString(file);
    yield LicenseEntryWithLineBreaks([name], '$note\n\n$text'.trim());
  }
}

bool _registered = false;

/// Opens the page with every licence in the app.
void openLicenses(BuildContext context) {
  if (!_registered) {
    LicenseRegistry.addLicense(appLicenses);
    _registered = true;
  }
  showLicensePage(
    context: context,
    applicationName: 'Knight Buddy',
    applicationLegalese: '$authorCredit\n\n$appLicenseNotice',
  );
}
