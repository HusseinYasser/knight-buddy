#!/bin/sh
# The board library (chessground) brings about 40 piece sets and many board
# pictures. Some may not be shared freely, and the app uses only these six
# sets. The iPhone and Linux builds call this to leave the rest out; Android
# does the same in android/app/build.gradle.kts.
#
# Usage: drop_unused_art.sh <the flutter_assets folder of the build>
set -eu
keep="merida cburnett celtic fantasy rhosgfx mpchess"

art="$1/packages/chessground/assets"
for set in $keep; do
  [ -d "$art/piece_sets/$set" ] || { echo "error: piece set $set is missing in $art" >&2; exit 1; }
done
rm -rf "$art/boards"
for dir in "$art"/piece_sets/*/; do
  name=$(basename "$dir")
  case " $keep " in
    *" $name "*) ;;
    *) rm -rf "$dir" ;;
  esac
done
