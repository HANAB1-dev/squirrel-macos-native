#!/bin/bash
set -eu
# Source this script with SRC, OUT, BASE, and optionally ROOT / WORK set.
SDK="$(xcrun --sdk macosx --show-sdk-path)"
LIB="$BASE/Contents/Frameworks"
mkdir -p "$OUT/includes/Sparkle" "$OUT/cache"
cp "$SRC"/Sparkle/Sparkle/*.h "$OUT/includes/Sparkle/"
printf 'module Sparkle { header "Sparkle/Sparkle.h" export * link framework "Sparkle" }\n' > "$OUT/includes/module.modulemap"

prefix_flags=(-file-prefix-map "$SRC=Squirrel")
if [[ -n "${ROOT:-}" ]]; then
  prefix_flags+=(-file-prefix-map "$ROOT=SquirrelNative")
fi
if [[ -n "${WORK:-}" ]]; then
  prefix_flags+=(-file-prefix-map "$WORK=BuildWork")
fi

xcrun clang++ -target arm64-apple-macosx13.0 -isysroot "$SDK" -I "$SRC/librime/src" \
  -isystem "$SDK/System/Library/Frameworks/Tk.framework/Headers" \
  -c "$SRC/sources/CapsuleKeys.cc" -o "$OUT/CapsuleKeys.o"

common=("$OUT/CapsuleKeys.o" -sdk "$SDK" -target arm64-apple-macosx13.0 -swift-version 5 -enable-bare-slash-regex -parse-as-library
  -O "${prefix_flags[@]}"
  -module-cache-path "$OUT/cache" -I "$SRC/librime/src" -I "$OUT/includes"
  -Xcc -isystem -Xcc "$SDK/System/Library/Frameworks/Tk.framework/Headers"
  -import-objc-header "$SRC/sources/Squirrel-Bridging-Header.h" -L "$LIB" -lrime.1
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks)

build_squirrel() {
  xcrun swiftc "${common[@]}" -F "$LIB" -framework Sparkle -module-name Squirrel -whole-module-optimization "$SRC"/sources/*.swift -o "$1"
}
