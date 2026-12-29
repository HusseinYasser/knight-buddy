# What we use from others

Knight Buddy is built on the work of many people. This page lists everything in
the app that we did not make, who made it, and under which licence. Knight Buddy
as a whole is under the GNU GPL, version 3 only ([LICENSE](LICENSE)), because it
is linked with chess libraries that use that licence.

"OK" means: may be part of a GPL-3.0 app. Unless a row says otherwise, this
follows the
[list of the Free Software Foundation](https://www.gnu.org/licenses/license-list.html).
Checked on 2026-12-28.

Knight Buddy is an independent app. It is not made or approved by chess.com,
Lichess or the Stockfish team.

## Chess engine and libraries

| What | Author | Version and source | Licence | GPL-3.0 |
|---|---|---|---|---|
| Stockfish | The Stockfish developers ([list](https://github.com/official-stockfish/Stockfish/blob/sf_18/AUTHORS)) | 18, [source](https://github.com/official-stockfish/Stockfish/tree/sf_18), in `packages/stockfish/ios/Stockfish/src` | GPL-3.0 or later (each file says so) | OK |
| Stockfish neural networks `nn-c288c895ea92.nnue`, `nn-37f18f62d772.nnue` | Their uploaders, named on [the network list](https://tests.stockfishchess.org/nns) | Downloaded when the app is built, then part of the engine | CC0 1.0 ([networks repository](https://github.com/official-stockfish/networks)). Trained on Leela Chess Zero data, which is under the ODbL | OK |
| incbin (inside Stockfish) | Dale Weiler | [source](https://github.com/graphitemaster/incbin) | Public domain (Unlicense) | OK |
| stockfish, the Flutter package around the engine | Arjan Aswal | 1.8.1, [pub.dev](https://pub.dev/packages/stockfish), in `packages/stockfish`, **changed by us**: see [its README](packages/stockfish/README.md) | GPL-3.0 | OK |
| chessground (the board) | Lichess | 11.1.2, [source](https://github.com/lichess-org/flutter-chessground) | GPL-3.0 (no "or later") | OK |
| dartchess (the chess rules) | Lichess | 0.15.0, [source](https://github.com/lichess-org/dartchess) | GPL-3.0 (no "or later") | OK |

`packages/stockfish/ios/stockfish.podspec` still says "MIT", as the original
does. That is out of date: the package moved to the GPL in version 1.3.0 (see its
changelog).

## Piece sets

All six come with chessground, as pictures made from the sets on lichess.org.
Authors and licences are from
[Lichess's COPYING.md](https://github.com/lichess-org/lila/blob/master/COPYING.md).

| Set | Author | Licence | GPL-3.0 |
|---|---|---|---|
| Cburnett | Colin M.L. Burnett | GPL-2.0 or later | OK |
| Merida | Armando Hernandez Marroquin | GPL-2.0 or later | OK |
| Celtic, Fantasy | [Maurizio Monge](https://github.com/maurimo/chess-art) | MIT ([text](assets/licenses/chess-art-MIT.txt)) | OK |
| RhosGFX | [RhosGFX](https://rhosgfx.itch.io/vector-chess-pieces) | CC0 1.0 | OK |
| mpchess | [Maxime Chupin](https://github.com/chupinmaxime) | GPL-3.0 or later, [chosen by the author](https://github.com/lichess-org/lila/pull/12705) for Lichess. (His LaTeX package of the same name has another licence.) | OK |

**The other sets and board pictures in chessground are not in the app.** Many may
not be used commercially (CC BY-NC-SA), and some have no clear licence. They are
not in this repository, and every build leaves them out: Android in
`android/app/build.gradle.kts`, iPhone and Linux with `tool/drop_unused_art.sh`.
chessground has no sounds, and the app plays none.

## Fonts and icons

| What | Author | Source | Licence | GPL-3.0 |
|---|---|---|---|---|
| Nunito | The Nunito Project Authors | 3.602, [source](https://github.com/googlefonts/nunito) | [OFL 1.1](assets/fonts/Nunito-OFL.txt) | OK, fonts under the OFL may be bundled with any software |
| Comic Letters: Bangers without its digits and percent sign, **renamed and changed by us** | The Bangers Project Authors | 2.100, [source](https://github.com/googlefonts/bangers) | [OFL 1.1](assets/fonts/ComicLetters-OFL.txt), no reserved font name | OK, as above |
| Comic Digits: the digits and percent sign of Luckiest Guy, **renamed and changed by us** | Brian J. Bonislawsky, Astigmatic | 1.001, [source](https://github.com/google/fonts/tree/main/apache/luckiestguy) | [Apache 2.0](assets/fonts/ComicDigits-LICENSE.txt) | OK |
| Material Icons (only the icons we use) | Google | Comes with the Flutter SDK 3.50.3 | [CC BY 4.0](assets/licenses/MaterialIcons-LICENSE.txt) in the Flutter SDK; [Apache 2.0](https://github.com/google/material-design-icons/blob/master/LICENSE) at Google | OK, both |
| Cupertino Icons | Vladimir Kharlampidi | 1.0.9, [pub.dev](https://pub.dev/packages/cupertino_icons) | MIT | OK |

The move badges, the book, the clock, bolt and bullet pictures, the default
player picture and the paper background were drawn for this app.

## Pictures and data

| What | Author | Source | Licence | GPL-3.0 |
|---|---|---|---|---|
| The coach (`assets/coach`) | "Open Peeps" by [Pablo Stanley](https://www.openpeeps.com/), put together with [DiceBear](https://www.dicebear.com/styles/open-peeps/) | | CC0 1.0 for the drawings, also as offered by [DiceBear](https://www.dicebear.com/licenses/). DiceBear's own code is not in the app | OK |
| Puzzles (`assets/puzzles`) | [Lichess puzzle database](https://database.lichess.org/) | Taken 2026-12-19, [details](assets/puzzles/README.md) | CC0 1.0 | OK |
| Opening moves (`assets/openings`) | [Lichess openings dataset](https://github.com/lichess-org/chess-openings) | Taken 2026-12-19, [details](assets/openings/README.md) | Public domain / CC0 1.0 | OK |

The logo (`assets/brand`) and the app icons made from it are our own drawing, made
by `tool/brand/knight.py`.

## Ideas and formulas from Lichess

- **Accuracy** (`lib/learning/accuracy.dart`): the formulas are the ones Lichess
  describes at <https://lichess.org/page/accuracy>. How the moves are weighed
  follows the code of the Lichess server,
  [AccuracyPercent.scala](https://github.com/lichess-org/lila/blob/master/modules/analyse/src/main/AccuracyPercent.scala),
  and `test/audit/accuracy_lichess_test.dart` writes that calculation out again.
  That code is under the AGPL-3.0 or later, so we treat these two files as under
  the AGPL-3.0 too, and they say so at the top. Section 13 of the GPL allows
  combining the two. Our result differs a little: opening moves do not count, and
  we do not add the extra point Lichess gives to imperfect moves.
- **Winning chances** (`lib/engine/score.dart`): the published formula only.
- **Limits for an inaccuracy, a mistake and a blunder**
  (`lib/analysis/move_review.dart`): 5, 10 and 20 percent of the winning chances,
  the numbers chess.com publishes. No code was taken.
- **Endgame rule** (`lib/learning/mistake_tag.dart`): "six or fewer pieces" is
  the limit used in [scalachess](https://github.com/lichess-org/scalachess)
  (MIT). No code was taken.

## Flutter and Dart packages in the app

The app's own licence page (More, About, Licenses) shows the full licence texts.

- **BSD-3-Clause, OK.** By the Dart project authors or the Flutter authors:
  args 2.7.0, async 2.13.1, characters 1.4.1, cli_util 0.6.2, code_assets
  2.2.0, collection 1.19.1, crypto 3.0.8, cupertino_ui 1.1.8, ffi 2.2.0, file
  7.0.1, flutter 3.50.3 (with flutter_localizations and flutter_web_plugins),
  hooks 2.2.0, http 1.7.0, http_parser 4.1.3, intl 0.20.3, jni 1.3.0,
  jni_flutter 1.1.1, jni_util 1.0.1, listen 1.0.1, logging 1.3.0, material_ui
  1.14.0, meta 1.19.0, objective_c 9.6.4, package_config 3.0.0, path 1.9.1,
  path_provider 2.1.7, path_provider_android 2.3.2, path_provider_foundation
  2.6.1, path_provider_linux 2.2.3, path_provider_platform_interface 2.1.3,
  path_provider_windows 2.3.1, platform 3.2.0, plugin_platform_interface
  2.1.8, pub_semver 2.2.1, record_use 1.1.1, shared_preferences 2.5.6,
  shared_preferences_android 2.5.5, shared_preferences_foundation 2.6.2,
  shared_preferences_linux 2.4.1, shared_preferences_platform_interface 2.4.2,
  shared_preferences_web 2.4.3, shared_preferences_windows 2.4.1, source_span
  1.10.2, string_scanner 1.4.1, term_glyph 1.2.2, typed_data 1.4.0,
  vector_math 2.4.3, web 1.1.2, xdg_directories 1.1.0.
- **Apache-2.0, OK:** clock 1.1.3, material_color_utilities 0.13.0.
- **MIT, OK:** cupertino_icons 1.0.9, yaml 3.1.4.
- **GPL-3.0:** chessground, dartchess and stockfish, see above.
- **The Flutter engine** (3.50.3, listed as `sky_engine`) holds many smaller
  libraries, such as Skia, ICU, HarfBuzz and FreeType. Their texts are collected
  by Flutter and shown on the licence page. We did not check each one by hand.

Some of these are only used on some systems, or only while building.

## Android libraries in the app

- AndroidX libraries, The Android Open Source Project: Apache-2.0, OK.
- Kotlin standard library and kotlinx.coroutines 1.9.0, JetBrains and
  contributors: Apache-2.0, OK.

## Only used for development, not in the app

flutter_test, flutter_lints and what they need (boolean_selector 2.1.2,
leak_tracker 11.0.2, leak_tracker_flutter_testing 3.0.10, leak_tracker_testing
3.0.2, lints 6.1.0, matcher 0.12.20, stack_trace 1.12.2, stream_channel 2.1.4,
test_api 0.7.14, vm_service 15.4.0): BSD-3-Clause, and fake_async 1.3.3
Apache-2.0.
