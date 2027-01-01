#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <Squirrel.app> <plain.pdf>" >&2
  exit 2
fi

app="$1"
plain_pdf="$2"
res="$app/Contents/Resources"

test -f "$res/rime.pdf"
test -f "$plain_pdf"

for loc in en zh-Hans zh-Hant; do
  test -d "$res/$loc.lproj"
  cp "$res/rime.pdf" "$res/$loc.lproj/SquirrelMode.pdf"
done

mkdir -p "$res/zh_HK.lproj"
cp "$res/zh-Hant.lproj/"*.strings "$res/zh_HK.lproj/"
cp "$plain_pdf" "$res/zh_HK.lproj/SquirrelMode.pdf"

for mode in Hans Hant; do
  /usr/libexec/PlistBuddy -c "Set :ComponentInputModeDict:tsInputModeListKey:im.rime.inputmethod.Squirrel.$mode:tsInputModeMenuIconFileKey SquirrelMode.pdf" "$app/Contents/Info.plist"
done
