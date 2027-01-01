#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
domain="org.example.SquirrelNativeTest.$(uuidgen)"
dir="$(mktemp -d "${TMPDIR:-/tmp}/squirrel-cursor.XXXXXXXX")"
trap 'defaults delete "$domain" >/dev/null 2>&1 || true; rm -rf "$dir"' EXIT
xcrun swiftc scripts/cursor-preference.swift -o "$dir/cursor"
run() { "$dir/cursor" "$domain" "$dir/saved.plist" "$dir/unset" "$1"; }
defaults write "$domain" Other -string before
run enable
test -f "$dir/unset"
run disable
if defaults read "$domain" AppleLanguages >/dev/null 2>&1; then exit 1; fi
defaults write "$domain" AppleLanguages -array zh-Hans en
before="$(defaults read "$domain" AppleLanguages)"
run enable
run enable
defaults read "$domain" AppleLanguages | grep -q 'zh-Hant-HK'
if plutil -extract Other raw "$dir/saved.plist" >/dev/null 2>&1; then exit 1; fi
defaults write "$domain" Other -string after
run disable
[[ "$(defaults read "$domain" AppleLanguages)" == "$before" ]]
[[ "$(defaults read "$domain" Other)" == after ]]
defaults export "$domain" "$dir/saved.plist"
defaults write "$domain" Other -string legacy
run disable
[[ "$(defaults read "$domain" Other)" == legacy ]]
if run disable; then exit 1; fi
echo "PASS cursor unset, idempotence, key isolation, legacy backup and missing backup"
