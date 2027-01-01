#!/usr/bin/env bash
# Signs the app that GitHub built for a version tag, and uploads it as a draft
# release. Run it from the repo's folder:
#
#   tool/sign_release.sh v1.0.0
set -euo pipefail

tag=$1
dir=$(mktemp -d)
apk=$dir/knight-buddy-${tag#v}-arm64-v8a.apk

# Download the unsigned app that GitHub built for this tag.
run=$(gh run list --workflow release.yml --commit "$(git rev-parse "$tag^{commit}")" \
  --status success --json databaseId --jq '.[0].databaseId // error("no finished build")')
gh run download "$run" --name unsigned-apk --dir "$dir"

# Sign it. apksigner asks for the key's password. It must not move files around
# inside the app, or the signature does not fit F-Droid's build of the same code.
read -rep "Path to release.p12: " key
apksigner sign --ks "${key/#\~/$HOME}" --alignment-preserved true \
  --out "$apk" "$dir/app-arm64-v8a-release.apk"

# Stop if this is not the key that earlier releases were signed with.
apksigner verify --print-certs "$apk" | grep -Ff docs/release-certificate.txt ||
  { echo "Wrong key: see docs/release-certificate.txt" >&2; exit 1; }

gh release create "$tag" "$apk" --draft --verify-tag \
  --title "Knight Buddy ${tag#v}" --notes-file "docs/releases/$tag.md"
echo "Draft created. Try it on a phone before you publish it: $apk"
