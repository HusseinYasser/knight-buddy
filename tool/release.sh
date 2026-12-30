#!/usr/bin/env bash
# Builds, signs and uploads a release as a draft. Run it on main:
#
#   tool/release.sh
#
# The key stays on this computer: apksigner asks for its password, and nothing
# here stores or prints it. Look at the draft on GitHub, then publish it there.
set -euo pipefail
cd "$(dirname "$0")/.."

repo=HusseinYasser/knight-buddy
app_id=io.github.husseinyasser.knightbuddy
key=${KNIGHT_BUDDY_KEY:-$HOME/knight-buddy-key/release.p12}
: "${ANDROID_HOME:=$HOME/Android/Sdk}"
certificate=docs/release-certificate.txt

# apksigner needs Java: the one in JAVA_HOME, or the one Flutter builds with.
: "${JAVA_HOME:=$(flutter config --machine | sed -n 's/.*"jdk-dir": *"\([^"]*\)".*/\1/p')}"
export ANDROID_HOME JAVA_HOME PATH="$JAVA_HOME/bin:$PATH"

stop() { echo "Stopped: $*" >&2; exit 1; }

full=$(sed -n 's/^version: //p' pubspec.yaml)
version=${full%+*}
code=${full#*+}
tag=v$version
notes=docs/releases/$tag.md
tools=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)

# What is released must be on GitHub, unchanged and checked.
command -v java >/dev/null || stop "no Java: set JAVA_HOME"
[ -f "$key" ] || stop "no key at $key"
[ -f "$notes" ] || stop "write the release notes in $notes first"
[ -z "$(git status --porcelain)" ] || stop "there are changes that are not committed"
git fetch -q origin main
commit=$(git rev-parse HEAD)
[ "$commit" = "$(git rev-parse origin/main)" ] || stop "this is not the newest main"
if gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
  stop "$tag exists already. Raise the version in pubspec.yaml"
fi
for check in 'Analyze and test' 'Android build'; do
  result=$(gh api "repos/$repo/commits/$commit/check-runs" \
    --jq "[.check_runs[] | select(.name == \"$check\")][0].conclusion")
  [ "$result" = success ] || stop "the check \"$check\" has not passed on this commit"
done

out=build/release/$tag
rm -rf "$out"
mkdir -p "$out"
apk=$out/knight-buddy-$version-arm64-v8a.apk

flutter pub get --enforce-lockfile
flutter build apk --release --split-per-abi --target-platform android-arm64

echo "Signing. Type the key's password when asked."
"$tools/apksigner" sign --ks "$key" --ks-key-alias knightbuddy --out "$apk" \
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
rm -f "$apk.idsig"

# Look at the finished file, not at what the build was asked to do.
info=$("$tools/aapt" dump badging "$apk")
grep -q "^package: name='$app_id' versionCode='$code' versionName='$version'" \
  <<<"$info" || stop "wrong app ID or version in $apk"
! grep -q debuggable <<<"$info" || stop "$apk is a debug build"
signer=$("$tools/apksigner" verify --print-certs "$apk" |
  sed -n 's/^.*certificate SHA-256 digest: //p' | sort -u)
[ -f "$certificate" ] ||
  stop "put this in $certificate and in the README, once: $signer"
[ "$signer" = "$(tr -d '[:space:]' <"$certificate")" ] ||
  stop "signed with another key than $certificate says"

(cd "$out" && sha256sum ./*.apk | sed 's| \./| |' >SHA256SUMS)
cat "$out/SHA256SUMS"

gh release create "$tag" "$apk" "$out/SHA256SUMS" -R "$repo" --draft \
  --target "$commit" --title "Knight Buddy $version" --notes-file "$notes"
echo "The draft is ready. Try the file on a phone, then publish the draft."
