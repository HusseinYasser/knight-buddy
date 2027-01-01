#!/usr/bin/env bash
# Builds a release again from its code, and checks that the published app is the
# same. Linux only. Run it from the repo's folder:
#
#   tool/verify_release.sh v1.0.1
#   tool/verify_release.sh v1.0.1 signed.apk    (an app you already have)
set -euo pipefail

for tool in curl flutter apksigner apksigcopier; do
  command -v "$tool" >/dev/null || { echo "Install $tool: see docs/BUILDING.md" >&2; exit 1; }
done

tag=$1
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
signed=${2:-$dir/signed.apk}
[ $# -gt 1 ] || curl -fL -o "$signed" \
  "https://github.com/HusseinYasser/knight-buddy/releases/download/$tag/knight-buddy-${tag#v}-arm64-v8a.apk"

# Is it signed with our key?
apksigner verify --print-certs "$signed" | grep -Ff docs/release-certificate.txt ||
  { echo "NOT OURS: signed with another key" >&2; exit 1; }

# Dart writes the build's folder into the app, so build where GitHub does.
build=/home/runner/work/knight-buddy/knight-buddy
[ -w "${build%/*}" ] ||
  { echo "First run: sudo install -d -o \$USER ${build%/*}" >&2; exit 1; }
git worktree add --detach "$build" "$tag"
trap 'git worktree remove --force "$build"; rm -rf "$dir"' EXIT

# Patch a copy of Flutter, as release.yml does.
cp -r "$(dirname "$(realpath "$(command -v flutter)")")/.." "$dir/flutter"
git -C "$dir/flutter" apply "$build/tool/flutter-sorted-assets.patch"
rm -f "$dir/flutter/bin/cache/flutter_tools.snapshot"

(
  cd "$build"
  export PATH="$dir/flutter/bin:$PATH" ORG_GRADLE_PROJECT_unsigned=true
  flutter pub get --enforce-lockfile
  flutter build apk --release --split-per-abi --target-platform android-arm64
)

# The signature of the published app only fits our build if both are the same.
if apksigcopier compare "$signed" \
  --unsigned "$build/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"; then
  echo "SAME: the published app was built from the code of $tag"
else
  echo "DIFFERENT: the published app is not what the code of $tag builds here" >&2
  exit 1
fi
