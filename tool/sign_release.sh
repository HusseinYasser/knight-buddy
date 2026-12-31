#!/usr/bin/env bash
# Signs the app that GitHub built for a version tag, and uploads it as a draft
# release:
#
#   tool/sign_release.sh v1.0.0
#
# The key stays on this computer. apksigner asks for its password.
set -euo pipefail
cd "$(dirname "$0")/.."

tag=${1:?"which version? For example: tool/sign_release.sh v1.0.0"}
repo=HusseinYasser/knight-buddy
app_id=io.github.husseinyasser.knightbuddy
key=${KNIGHT_BUDDY_KEY:-$HOME/knight-buddy-key/release.p12}
tools=$(ls -d "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/* | sort -V | tail -1)
# apksigner needs Java: the one in JAVA_HOME, or the one Flutter builds with.
: "${JAVA_HOME:=$(flutter config --machine | sed -n 's/.*"jdk-dir": *"\([^"]*\)".*/\1/p')}"
export PATH="$JAVA_HOME/bin:$PATH"
out=build/release/$tag
apk=$out/knight-buddy-${tag#v}-arm64-v8a.apk

stop() { echo "Stopped: $*" >&2; exit 1; }

# The build of exactly this tag, and the notes as they were in it.
commit=$(gh api "repos/$repo/commits/$tag" --jq .sha)
run=$(gh run list -R "$repo" --workflow release.yml --event push --branch "$tag" \
  --commit "$commit" --status success --json databaseId --jq '.[0].databaseId // empty')
[ -n "$run" ] || stop "GitHub has no finished build for $tag"
rm -rf "$out"
gh run download "$run" -R "$repo" --name unsigned-apk --dir "$out/unsigned"
git fetch -q origin tag "$tag"
git show "$commit:docs/releases/$tag.md" >"$out/notes.md"

"$tools/apksigner" sign --ks "$key" --ks-key-alias knightbuddy \
  --v4-signing-enabled false --out "$apk" "$out"/unsigned/*.apk

# Look at the finished file before anyone else does.
"$tools/aapt" dump badging "$apk" >"$out/info.txt"
grep -q "^package: name='$app_id' .*versionName='${tag#v}'" "$out/info.txt" ||
  stop "wrong app or version"
signer=$("$tools/apksigner" verify --print-certs "$apk" |
  sed -n 's/^.*certificate SHA-256 digest: //p' | sort -u)
[ "$signer" = "$(cat docs/release-certificate.txt)" ] ||
  stop "the signer is $signer, not the one in docs/release-certificate.txt"

(cd "$out" && sha256sum "${apk##*/}" | tee SHA256SUMS)
gh release create "$tag" "$apk" "$out/SHA256SUMS" -R "$repo" --draft --verify-tag \
  --title "Knight Buddy ${tag#v}" --notes-file "$out/notes.md"
echo "The draft is ready. Try $apk on a phone, then publish the draft."
