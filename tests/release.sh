#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/upstream.sh
tmp="$(mktemp -d "${TMPDIR:-/tmp}/squirrel-release.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
version="$(tr -d '[:space:]' < VERSION)"
main="Squirrel-Native-v$version-arm64.zip"
preview="CapsulePreview-v$version-arm64.zip"
out="${OUT_DIR:-dist}"
(cd "$out" && shasum -a 256 -c "$main.sha256" "$preview.sha256")
USER=li bash scripts/verify-release.sh "$out/$main" "$out/$preview"
echo "PASS short username and both license manifests"

mkdir "$tmp/fixture"
printf '/Users/li/Documents/example' > "$tmp/fixture/path.txt"
if perl scripts/check-paths.pl scripts/vendor-paths.sha256 "$tmp/fixture"; then exit 1; fi
printf 'application list library' > "$tmp/fixture/path.txt"
perl scripts/check-paths.pl scripts/vendor-paths.sha256 "$tmp/fixture"
echo "PASS real path rejected, substring accepted"

ditto -x -k --rsrc "$out/$main" "$tmp/custom"
res="$tmp/custom/Squirrel.app/Contents/Resources"
menu="$res/rime.pdf"
cursor="$res/zh_HK.lproj/SquirrelMode.pdf"
for loc in en zh-Hans zh-Hant; do
  cmp "$menu" "$res/$loc.lproj/SquirrelMode.pdf"
done
unzip -p "$out/$preview" CapsulePreview.app/Contents/Resources/rime.pdf > "$tmp/preview.pdf"
cmp "$menu" "$tmp/preview.pdf"
test -s "$cursor"
if cmp -s "$menu" "$cursor" || LC_ALL=C grep -aq '/Font' "$menu" "$cursor"; then
  echo "FAIL: menu and cursor must be distinct, font-free PDF templates" >&2
  exit 1
fi
echo "PASS geometric menu and cursor resources"
if check_base "$tmp/custom/Squirrel.app"; then exit 1; fi
if check_revision "$tmp" "$SQUIRREL_REV" 2>/dev/null; then exit 1; fi
echo "PASS custom base and unverified revision rejected"

report="$out/Build-v$version-arm64.txt"
for hash in "$SQUIRREL_REV" "$LIBRIME_REV" "$SPARKLE_REV" "$BASE_CD_HASH"; do
  grep -Fq "$hash" "$report"
done
for file in "$main" "$preview"; do
  grep -Fqx "$(cat "$out/$file.sha256")" "$report"
done
echo "PASS build report pins and outputs"
